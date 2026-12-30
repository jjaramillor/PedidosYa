param(
 [Parameter(Mandatory)][string]$Domain,
 [Parameter(Mandatory)][string]$SmtpHost,
 [Parameter(Mandatory)][string]$Sender,
 [Parameter(Mandatory)][string]$TermsVersion,
 [Parameter(Mandatory)][string]$PrivacyVersion,
 [ValidateRange(1,65535)][int]$SmtpPort=587,
 [string]$SmtpUser='',
 [Security.SecureString]$SmtpPassword,
 [ValidatePattern('^[a-z0-9][a-z0-9-]{0,39}$')][string]$Name='pilot'
)
$ErrorActionPreference='Stop'
$repoRoot=Split-Path -Parent $PSScriptRoot
$domainName=$Domain.Trim().ToLowerInvariant()
if($domainName.Length -gt 253 -or $domainName -notmatch '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' -or $domainName -match '\.(local|test|invalid)$') {throw 'Indica solo un dominio público DNS, sin esquema, puerto ni ruta.'}
if($SmtpHost -notmatch '^[a-zA-Z0-9.-]+$' -or $SmtpHost -match '^(localhost|127\.|0\.0\.0\.0)' -or $SmtpHost -match '\.(local|test|invalid)$'){throw 'Indica el host SMTP externo.'}
try {$mail=[Net.Mail.MailAddress]::new($Sender)} catch {throw 'Remitente inválido.'}
if($mail.Address -ne $Sender -or $mail.Host -notmatch '\.' -or $mail.Host -match '\.(local|test|invalid)$'){throw 'Usa un remitente de dominio público verificado.'}
if([string]::IsNullOrWhiteSpace($TermsVersion) -or [string]::IsNullOrWhiteSpace($PrivacyVersion)){throw 'Indica las versiones publicadas de políticas.'}
$privateRoot=Join-Path $repoRoot ".artifacts/pilot/$Name"
if(Test-Path -LiteralPath $privateRoot){throw 'El destino ya existe. No se sobrescribe ni se rotan claves existentes.'}
New-Item -ItemType Directory -Path $privateRoot -Force | Out-Null
if($IsWindows){
 $acl=Get-Acl -LiteralPath $privateRoot
 $acl.SetAccessRuleProtection($true,$false)
 foreach($identity in @([Security.Principal.WindowsIdentity]::GetCurrent().User,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'),[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))){
  $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($identity,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
 }
 Set-Acl -LiteralPath $privateRoot -AclObject $acl
} else {
 & chmod 700 $privateRoot
 if($LASTEXITCODE -ne 0){throw 'No se pudo proteger el directorio privado.'}
}
function New-PrivateKey { [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)) }
$postgres=New-PrivateKey;$redis=New-PrivateKey
$password=''
if($SmtpPassword){$password=[Net.NetworkCredential]::new('', $SmtpPassword).Password}
$config=[ordered]@{
 Environment='Production';PublicOrigin="https://$domainName";AllowedHosts=$domainName
 Forwarding=@{Enabled=$true;TrustedProxies=@('172.30.90.10')}
 ConnectionStrings=@{Postgres="Host=postgres;Database=delivery;Username=delivery;Password=$postgres";Redis="redis:6379,password=$redis,abortConnect=false"}
 Identity=@{JwtKey=(New-PrivateKey);OtpKey=(New-PrivateKey);SmtpHost=$SmtpHost;SmtpPort=$SmtpPort;SmtpTls=$true;SmtpUser=$SmtpUser;SmtpPassword=$password;Sender=$Sender;TermsVersion=$TermsVersion;PrivacyVersion=$PrivacyVersion}
 DataProtection=@{KeyPath='/app/keys'};Documents=@{Root='/app/uploads'}
 Payments=@{Provider='manual';AccessToken='';PublicKey='';WebhookSecret=''}
 Messaging=@{RunWorker=$true};BootstrapAdminEmail='';OTEL_EXPORTER_OTLP_ENDPOINT=''
}
$config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $privateRoot 'config.private.json') -Encoding utf8
[IO.File]::WriteAllText((Join-Path $privateRoot 'postgres.password'),$postgres)
[IO.File]::WriteAllText((Join-Path $privateRoot 'redis.conf'),"appendonly yes`nprotected-mode yes`nbind 0.0.0.0`nrequirepass $redis`n")
$portablePath=$privateRoot.Replace('\','/')
@("PILOT_DOMAIN=$domainName","PILOT_PRIVATE_DIR=$portablePath") | Set-Content -LiteralPath (Join-Path $privateRoot 'compose.env') -Encoding utf8
if(-not $IsWindows){
 # The private parent is 0700; mounted files must also be readable by non-root containers.
 foreach($file in Get-ChildItem -LiteralPath $privateRoot -File){
  & chmod 644 $file.FullName
  if($LASTEXITCODE -ne 0){throw 'No se pudieron preparar permisos de lectura del contenedor.'}
 }
}
Write-Output 'Configuración privada creada. No se inició Docker, contactó SMTP ni publicó el dominio. No se verificaron DNS, certificado, credenciales SMTP ni políticas.'
