$ErrorActionPreference = 'Stop'

$androidDir = $PSScriptRoot
$projectDir = Split-Path -Parent $androidDir
$keystorePath = Join-Path $androidDir 'upload-keystore-reset.p12'
$propertiesPath = Join-Path $androidDir 'key.properties'

if (-not (Test-Path -LiteralPath $keystorePath)) {
    throw "Keystore not found: $keystorePath"
}

function ConvertTo-PlainText([Security.SecureString] $Value) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
    try {
        [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

function Escape-PropertiesValue([string] $Value) {
    $escaped = $Value.Replace('\', '\\').Replace(':', '\:').Replace('=', '\=')
    if ($escaped.StartsWith(' ')) {
        $escaped = '\' + $escaped
    }
    return $escaped
}

$alias = Read-Host 'Keystore key alias [nadda]'
if ([string]::IsNullOrWhiteSpace($alias)) {
    $alias = 'nadda'
}
$storePasswordSecure = Read-Host 'Keystore password' -AsSecureString
$keyPasswordSecure = Read-Host 'Key password (press Enter if same as keystore password)' -AsSecureString
$storePassword = ConvertTo-PlainText $storePasswordSecure
$keyPassword = ConvertTo-PlainText $keyPasswordSecure
if ([string]::IsNullOrEmpty($keyPassword)) {
    $keyPassword = $storePassword
}

$properties = @(
    'storeFile=../upload-keystore-reset.p12'
    "storePassword=$(Escape-PropertiesValue $storePassword)"
    "keyAlias=$(Escape-PropertiesValue $alias)"
    "keyPassword=$(Escape-PropertiesValue $keyPassword)"
)
Set-Content -LiteralPath $propertiesPath -Value $properties -Encoding ASCII
$storePassword = $null
$keyPassword = $null
$storePasswordSecure.Dispose()
$keyPasswordSecure.Dispose()

Push-Location $projectDir
try {
    $flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
    if ($flutterCommand) {
        & $flutterCommand.Source build appbundle --release
    }
    else {
        $flutterBat = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'
        if (-not (Test-Path -LiteralPath $flutterBat)) {
            throw 'Flutter was not found on PATH or at %USERPROFILE%\flutter\bin\flutter.bat.'
        }
        & $flutterBat build appbundle --release
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Release build failed with exit code $LASTEXITCODE. The local key.properties file was kept for retrying."
    }
}
finally {
    Pop-Location
}
