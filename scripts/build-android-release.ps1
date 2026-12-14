param(
    [Parameter(Mandatory)][string]$ApiUrl,
    [Parameter(Mandatory)][string]$WebUrl,
    [ValidateSet('apk','appbundle')][string]$Format='apk',
    [switch]$CheckOnly
)
$ErrorActionPreference='Stop'
foreach($value in @($ApiUrl,$WebUrl)) {
    $uri=$null
    if(-not [Uri]::TryCreate($value,[UriKind]::Absolute,[ref]$uri) -or
       $uri.Scheme -ne 'https' -or $uri.IsLoopback -or $uri.UserInfo -or
       $uri.Query -or $uri.Fragment -or $uri.AbsolutePath -ne '/') {
        throw 'API y web requieren orígenes HTTPS sin credenciales, ruta, consulta ni fragmento; localhost no es válido.'
    }
}
foreach($name in @('STORE_FILE','STORE_PASSWORD','KEY_ALIAS','KEY_PASSWORD')) {
    if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable("DELIVERY_ANDROID_$name"))) {
        throw "Falta la variable privada DELIVERY_ANDROID_$name."
    }
}
$storePath=[IO.Path]::GetFullPath($env:DELIVERY_ANDROID_STORE_FILE)
if([IO.Path]::GetPathRoot($storePath) -ne 'D:\' -or -not(Test-Path -LiteralPath $storePath -PathType Leaf)) {
    throw 'El almacén privado de firma debe existir en D.'
}
if($CheckOnly){Write-Output 'Prevalidación estructural aprobada; no verifica contraseña, certificado, DNS ni dispositivo.';return}
. (Join-Path $PSScriptRoot 'android-env.ps1')
$mobileRoot=Join-Path (Split-Path -Parent $PSScriptRoot) 'clients/mobile'
Push-Location $mobileRoot
try {
    & "$flutterRoot/bin/flutter.bat" --no-version-check build $Format --release "--dart-define=API_URL=$($ApiUrl.TrimEnd('/'))" "--dart-define=WEB_URL=$($WebUrl.TrimEnd('/'))" '--dart-define=ALLOW_HTTP=false'
    if($LASTEXITCODE -ne 0){throw 'Falló la compilación Android firmada.'}
    Write-Output 'Compilación terminada; verificar certificado y probar en Android físico antes de distribuir.'
}
finally {Pop-Location}
