$ErrorActionPreference='Stop'
$script=Join-Path $PSScriptRoot 'build-android-release.ps1'
$testRoot=Join-Path (Split-Path -Parent $PSScriptRoot) '.artifacts/validation/android-release'
New-Item -ItemType Directory -Force -Path $testRoot | Out-Null
$store=Join-Path $testRoot 'not-a-real-keystore.jks'
Set-Content -LiteralPath $store -Value 'Structural test only; not a signing key.'
$names=@('STORE_FILE','STORE_PASSWORD','KEY_ALIAS','KEY_PASSWORD')
$saved=@{}
foreach($name in $names){$saved[$name]=[Environment]::GetEnvironmentVariable("DELIVERY_ANDROID_$name")}
try {
    $env:DELIVERY_ANDROID_STORE_FILE=$store
    $env:DELIVERY_ANDROID_STORE_PASSWORD='test-only'
    $env:DELIVERY_ANDROID_KEY_ALIAS='test-only'
    $env:DELIVERY_ANDROID_KEY_PASSWORD='test-only'
    $cases=@(
        @('https://api.example.org','https://web.example.org',$true),
        @('http://api.example.org','https://web.example.org',$false),
        @('https://localhost','https://web.example.org',$false),
        @('https://127.0.0.1','https://web.example.org',$false),
        @('https://user:password@api.example.org','https://web.example.org',$false),
        @('https://api.example.org/path','https://web.example.org',$false),
        @('https://api.example.org','https://web.example.org?secret=value',$false),
        @('https://api.example.org','https://web.example.org#fragment',$false)
    )
    foreach($case in $cases){
        $passed=$false
        try { & $script -ApiUrl $case[0] -WebUrl $case[1] -CheckOnly | Out-Null; $passed=$true } catch {}
        if($passed -ne $case[2]){throw 'Resultado inesperado en validación de origen Android.'}
    }
    foreach($name in $names){
        $value=[Environment]::GetEnvironmentVariable("DELIVERY_ANDROID_$name")
        [Environment]::SetEnvironmentVariable("DELIVERY_ANDROID_$name",$null)
        $rejected=$false
        try { & $script -ApiUrl 'https://api.example.org' -WebUrl 'https://web.example.org' -CheckOnly | Out-Null } catch {$rejected=$true}
        [Environment]::SetEnvironmentVariable("DELIVERY_ANDROID_$name",$value)
        if(-not $rejected){throw 'Se permitió firma incompleta.'}
    }
    Write-Output '12 comprobaciones aprobadas; sin compilar, firmar ni realizar conexiones.'
}
finally {foreach($name in $names){[Environment]::SetEnvironmentVariable("DELIVERY_ANDROID_$name",$saved[$name])}}
