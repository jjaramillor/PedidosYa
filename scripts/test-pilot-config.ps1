$ErrorActionPreference='Stop'
$repoRoot=Split-Path -Parent $PSScriptRoot
$testRoot=Join-Path $repoRoot '.artifacts/validation/pilot-config-tests'
New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
$taskShell=(Get-Command pwsh -ErrorAction Stop).Source
$checker=Join-Path $PSScriptRoot 'check-pilot-config.ps1'
$cases=0
function New-TestConfiguration {
 return @{
  Environment='Production';PublicOrigin='https://pilot.validation-demo.pe';AllowedHosts='pilot.validation-demo.pe'
  Forwarding=@{Enabled=$false;TrustedProxies=@()}
  ConnectionStrings=@{Postgres='Host=private-db;Database=synthetic';Redis='private-redis:6379'}
  Identity=@{JwtKey=('SENSITIVE_JWT_'+[guid]::NewGuid().ToString('N'));OtpKey=('SENSITIVE_OTP_'+[guid]::NewGuid().ToString('N'));SmtpHost='smtp.validation-demo.pe';SmtpTls=$true;Sender='noreply@validation-demo.pe';TermsVersion='test-terms';PrivacyVersion='test-privacy'}
  DataProtection=@{KeyPath='/private/keys'};Documents=@{Root='/private/documents'}
  Payments=@{Provider='manual'};Messaging=@{RunWorker=$true};BootstrapAdminEmail=''
 }
}
function Test-Configuration([string]$Name,$Configuration,[int]$ExpectedExit) {
 $fixture=Join-Path $testRoot ($Name+'.json')
 $Configuration|ConvertTo-Json -Depth 8|Set-Content -LiteralPath $fixture -Encoding utf8
 $taskOutput=(& $taskShell -NoProfile -File $checker -ConfigurationPath $fixture -Json 2>(Join-Path $testRoot ($Name+'.err'))) -join "`n"
 if($LASTEXITCODE -ne $ExpectedExit){throw "Resultado inesperado en comprobación: $Name"}
 $report=$taskOutput|ConvertFrom-Json
 if($report.readyConfiguration -ne ($ExpectedExit -eq 0)){throw "Estado inconsistente: $Name"}
 foreach($secret in @($Configuration.Identity.JwtKey,$Configuration.Identity.OtpKey)) {
  if(-not [string]::IsNullOrEmpty($secret) -and $taskOutput.Contains($secret)){throw 'La salida expuso una clave de prueba.'}
 }
 $script:cases++
}
Test-Configuration 'valid-structure' (New-TestConfiguration) 0
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Forwarding=@{Enabled=$true;TrustedProxies=@('10.0.0.10')};Test-Configuration 'explicit-proxy' $fixtureConfig 0
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Forwarding=@{Enabled=$true;TrustedProxies=@()};Test-Configuration 'missing-proxy' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Forwarding=@{Enabled=$true;TrustedProxies=@('*')};Test-Configuration 'unbounded-proxy' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Environment='Development';Test-Configuration 'development' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.PublicOrigin='http://pilot.validation-demo.pe';Test-Configuration 'http-origin' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.AllowedHosts='*';Test-Configuration 'wildcard-host' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.JwtKey='';Test-Configuration 'missing-key' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.OtpKey=$fixtureConfig.Identity.JwtKey;Test-Configuration 'shared-keys' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.SmtpHost='127.0.0.1';Test-Configuration 'local-smtp' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.SmtpTls=$false;Test-Configuration 'smtp-without-tls' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.Sender='noreply@delivery.test';Test-Configuration 'test-sender' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.DataProtection.KeyPath='';Test-Configuration 'missing-storage' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Identity.PrivacyVersion='';Test-Configuration 'missing-policy' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Payments.Provider='sandbox';Test-Configuration 'sandbox-mode' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.Messaging.RunWorker=$false;Test-Configuration 'disabled-worker' $fixtureConfig 1
$fixtureConfig=New-TestConfiguration;$fixtureConfig.BootstrapAdminEmail='synthetic@validation-demo.pe';Test-Configuration 'bootstrap-mode' $fixtureConfig 1
$invalid=Join-Path $testRoot 'invalid.json'
'{ "SENSITIVE_INVALID_INPUT":'|Set-Content -LiteralPath $invalid -Encoding utf8
$invalidOutput=(& $taskShell -NoProfile -File $checker -ConfigurationPath $invalid -Json 2>&1) -join "`n"
if($LASTEXITCODE -ne 2 -or $invalidOutput.Contains('SENSITIVE_INVALID_INPUT')){throw 'El error JSON no se procesó sin exponer contenido.'}
$cases++
Write-Output "$cases comprobaciones de configuración aprobadas; sin conexiones externas ni datos reales."
