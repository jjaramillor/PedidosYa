$ErrorActionPreference='Stop'
$repoRoot=Split-Path -Parent $PSScriptRoot
$taskShell=(Get-Command pwsh).Source
$name='qa-'+[guid]::NewGuid().ToString('N').Substring(0,10)
$privateRoot=Join-Path $repoRoot ".artifacts/pilot/$name"
$initializer=Join-Path $PSScriptRoot 'initialize-pilot.ps1'
$checker=Join-Path $PSScriptRoot 'check-pilot-config.ps1'
$compose=Join-Path $repoRoot 'infra/pilot/compose.yaml'
$output=(& $taskShell -NoProfile -File $initializer -Domain 'pilot.configuration-example.org' -SmtpHost 'smtp.configuration-example.org' -Sender 'noreply@configuration-example.org' -TermsVersion 'qa-terms' -PrivacyVersion 'qa-privacy' -Name $name) -join "`n"
if($LASTEXITCODE -ne 0){throw 'Falló inicialización sintética.'}
$config=Get-Content -LiteralPath (Join-Path $privateRoot 'config.private.json') -Raw|ConvertFrom-Json
$databaseSecret=Get-Content -LiteralPath (Join-Path $privateRoot 'postgres.password') -Raw
$secrets=@($config.Identity.JwtKey,$config.Identity.OtpKey,$databaseSecret)
if(@($secrets|Sort-Object -Unique).Count -ne 3 -or @($secrets|Where-Object {$_ -notmatch '^[A-F0-9]{64}$'}).Count){throw 'Claves ausentes o compartidas.'}
foreach($secret in $secrets){if($output.Contains($secret)){throw 'Salida expone secreto.'}}
$report=(& $taskShell -NoProfile -File $checker -ConfigurationPath (Join-Path $privateRoot 'config.private.json') -Json) -join "`n"
if($LASTEXITCODE -ne 0 -or -not ($report|ConvertFrom-Json).readyConfiguration){throw 'La configuración generada no pasó la revisión estructural.'}
$raw=(& docker compose --env-file (Join-Path $privateRoot 'compose.env') -f $compose config --format json) -join "`n"
if($LASTEXITCODE -ne 0){throw 'Compose inválido.'}
$definition=$raw|ConvertFrom-Json
foreach($service in @('api','web','postgres','redis')){if(@($definition.services.$service.ports).Where({$null -ne $_}).Count){throw 'Servicio interno con puerto publicado.'}}
if($definition.services.api.environment.ASPNETCORE_ENVIRONMENT -ne 'Production'){throw 'Entorno incorrecto.'}
if($definition.services.edge.networks.pilot.ipv4_address -ne $config.Forwarding.TrustedProxies[0]){throw 'IP de proxy no coincide.'}
if($config.Payments.Provider -ne 'manual' -or -not $config.Messaging.RunWorker){throw 'Modo de pagos/trabajador incorrecto.'}
if(-not $config.ConnectionStrings.Postgres.Contains($databaseSecret)){throw 'Contraseña PostgreSQL distinta.'}
foreach($secret in $secrets){if($raw.Contains($secret)){throw 'Compose expone valores secretos.'}}
# Reinitialization must fail before touching existing private files.
$before=(Get-FileHash -LiteralPath (Join-Path $privateRoot 'config.private.json')).Hash
& $taskShell -NoProfile -File $initializer -Domain 'pilot.configuration-example.org' -SmtpHost 'smtp.configuration-example.org' -Sender 'noreply@configuration-example.org' -TermsVersion 'qa' -PrivacyVersion 'qa' -Name $name *> $null
if($LASTEXITCODE -eq 0 -or (Get-FileHash -LiteralPath (Join-Path $privateRoot 'config.private.json')).Hash -ne $before){throw 'Se sobrescribió configuración existente.'}
foreach($badDomain in @('https://example.org','example.org/path','example.org:443','example.org;injection','localhost')){
 & $taskShell -NoProfile -File $initializer -Domain $badDomain -SmtpHost 'smtp.configuration-example.org' -Sender 'noreply@configuration-example.org' -TermsVersion 'qa' -PrivacyVersion 'qa' -Name ($name+'-invalid') *> $null
 if($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath (Join-Path $repoRoot ".artifacts/pilot/$name-invalid"))){throw 'Se aceptó dominio inválido.'}
}
Write-Output 'Preparación privada y Compose aprobados: aislamiento de puertos, proxy, secretos distintos/no publicados, revisión estructural, rechazo de sobrescritura y cinco dominios inválidos. No se iniciaron servicios ni conexiones externas.'
