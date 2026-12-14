param([Parameter(Mandatory=$true)][string]$ConfigurationPath,[switch]$Json)
$ErrorActionPreference='Stop'
# Read-only structural review. Never print configured values or secret-bearing exceptions.
try {$pilot=Get-Content -LiteralPath $ConfigurationPath -Raw | ConvertFrom-Json}
catch {[Console]::Error.WriteLine('No se pudo leer un JSON de configuración válido. No se mostrará su contenido.');exit 2}
$checks=[Collections.Generic.List[object]]::new()
function Check-Pilot([string]$Name,[bool]$Passed,[string]$Action){$checks.Add([pscustomobject]@{check=$Name;passed=$Passed;action=$(if($Passed){''}else{$Action})})}
function Text-Present($Value){return -not [string]::IsNullOrWhiteSpace([string]$Value)}
function Remote-Host($Value){return (Text-Present $Value) -and ([string]$Value -notmatch '^(localhost|127\.|0\.0\.0\.0|::1|\[::1\])') -and ([string]$Value -notmatch '\.(local|test|invalid)$')}
Check-Pilot 'environment' ($pilot.Environment -in @('Production','Staging')) 'Revisar con Environment Production o Staging; Development es solo local.'
$origin=$null
$validOrigin=[Uri]::TryCreate([string]$pilot.PublicOrigin,[UriKind]::Absolute,[ref]$origin) -and $origin.Scheme -eq 'https' -and (Remote-Host $origin.Host) -and $origin.UserInfo -eq '' -and $origin.AbsolutePath -eq '/' -and $origin.Query -eq '' -and $origin.Fragment -eq ''
Check-Pilot 'public_https_origin' $validOrigin 'Definir el origen público HTTPS sin credenciales, ruta, consulta ni fragmento.'
$hosts=@(([string]$pilot.AllowedHosts).Split(';',[StringSplitOptions]::RemoveEmptyEntries)|ForEach-Object {$_.Trim()})
Check-Pilot 'allowed_hosts' ($validOrigin -and $hosts.Count -gt 0 -and $hosts -notcontains '*' -and $hosts -contains $origin.Host) 'AllowedHosts debe incluir el dominio público y excluir el comodín global.'
$validProxyConfiguration=$pilot.Forwarding.Enabled -is [bool]
if($validProxyConfiguration -and $pilot.Forwarding.Enabled){
 $trusted=@($pilot.Forwarding.TrustedProxies)
 $validProxyConfiguration=$trusted.Count -ge 1 -and $trusted.Count -le 16
 foreach($proxy in $trusted){$parsed=$null;if(-not [Net.IPAddress]::TryParse([string]$proxy,[ref]$parsed) -or $parsed.Equals([Net.IPAddress]::Any) -or $parsed.Equals([Net.IPAddress]::IPv6Any)){$validProxyConfiguration=$false}}
}
Check-Pilot 'trusted_proxy_configuration' $validProxyConfiguration 'Definir Forwarding:Enabled; si hay proxy, configurar 1–16 IP explícitas en TrustedProxies, sin rangos ni comodines.'
Check-Pilot 'automatic_forwarding_disabled' ($env:ASPNETCORE_FORWARDEDHEADERS_ENABLED -ine 'true') 'Retirar ASPNETCORE_FORWARDEDHEADERS_ENABLED=true; usar solo la configuración explícita de proxy.'
Check-Pilot 'postgres_connection' (Text-Present $pilot.ConnectionStrings.Postgres) 'Configurar PostgreSQL privado con persistencia y acceso restringido.'
Check-Pilot 'redis_connection' (Text-Present $pilot.ConnectionStrings.Redis) 'Configurar Redis privado y acceso restringido.'
$jwt=[string]$pilot.Identity.JwtKey;$otp=[string]$pilot.Identity.OtpKey
Check-Pilot 'jwt_key' ([Text.Encoding]::UTF8.GetByteCount($jwt) -ge 32 -and $jwt -notmatch '(?i)example|placeholder|change.?me|replace|demo') 'Usar una clave privada JWT de al menos 32 bytes, sin valores de ejemplo.'
Check-Pilot 'otp_key' ([Text.Encoding]::UTF8.GetByteCount($otp) -ge 32 -and $otp -notmatch '(?i)example|placeholder|change.?me|replace|demo') 'Usar una clave privada OTP de al menos 32 bytes, sin valores de ejemplo.'
Check-Pilot 'separate_keys' ((Text-Present $jwt) -and (Text-Present $otp) -and $jwt -cne $otp) 'Usar claves distintas para JWT y OTP.'
Check-Pilot 'smtp_host' (Remote-Host $pilot.Identity.SmtpHost) 'Definir el SMTP externo verificado; Mailpit/localhost no validan correo público.'
Check-Pilot 'smtp_tls' ($pilot.Identity.SmtpTls -is [bool] -and $pilot.Identity.SmtpTls) 'Habilitar TLS SMTP.'
$sender=$null
try {$sender=[Net.Mail.MailAddress]::new([string]$pilot.Identity.Sender)}catch{}
Check-Pilot 'sender' ($null -ne $sender -and (Remote-Host $sender.Host)) 'Definir un remitente válido de un dominio verificado.'
Check-Pilot 'policy_versions' ((Text-Present $pilot.Identity.TermsVersion) -and (Text-Present $pilot.Identity.PrivacyVersion)) 'Definir versiones publicadas de términos y privacidad.'
Check-Pilot 'persistent_keys' (Text-Present $pilot.DataProtection.KeyPath) 'Definir DataProtection:KeyPath en almacenamiento persistente y protegido.'
Check-Pilot 'persistent_documents' (Text-Present $pilot.Documents.Root) 'Definir Documents:Root en almacenamiento persistente privado.'
Check-Pilot 'manual_payment_mode' ($pilot.Payments.Provider -eq 'manual') 'Para la salida acordada usar Payments:Provider=manual, sin sandbox ni tarjeta.'
Check-Pilot 'outbox_worker' ($pilot.Messaging.RunWorker -is [bool] -and $pilot.Messaging.RunWorker) 'Habilitar el trabajador de Outbox/mantenimiento; no expiran pagos con el modo de pruebas manual.'
Check-Pilot 'bootstrap_disabled' (-not (Text-Present $pilot.BootstrapAdminEmail)) 'Retirar BootstrapAdminEmail del servicio normal: ese modo termina después de inicializar permisos.'
$failed=@($checks | Where-Object {-not $_.passed}).Count
$report=[pscustomobject]@{readyConfiguration=($failed -eq 0);failed=$failed;checks=@($checks);scope='Revisión estructural local: no prueba DNS, TLS real, SMTP, claves aleatorias, volúmenes, permisos, banco ni aceptación de lanzamiento.'}
if($Json){$report|ConvertTo-Json -Depth 5}else{$checks|Format-Table check,passed,action -Wrap;Write-Output $report.scope}
if($failed -gt 0){exit 1}
exit 0
