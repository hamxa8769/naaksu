# Builds the Windows installer and the Android APK into dist\.
#   powershell -ExecutionPolicy Bypass -File app\tool\build_installers.ps1
#   ... -Only windows | android     -Server https://your.domain
# Needs: Flutter, VS Build Tools (C++ and ATL), nuget.exe, Inno Setup 6, and for Android a JDK 21
# and the Android SDK (flutter config --android-sdk / --jdk-dir).
param(
    [string]$Server = 'https://naaksu.duckdns.org',
    [ValidateSet('all', 'windows', 'android')][string]$Only = 'all',
    [string]$TurnUrl = '', [string]$TurnUser = '', [string]$TurnPass = ''
)
$ErrorActionPreference = 'Stop'
$app = Split-Path $PSScriptRoot
$dist = Join-Path (Split-Path $app) 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$version = ((Select-String -Path "$app\pubspec.yaml" -Pattern '^version:\s*([\d.]+)').Matches[0].Groups[1]).Value
$defines = @("--dart-define=SERVER=$Server")
if ($TurnUrl) { $defines += "--dart-define=TURN_URL=$TurnUrl", "--dart-define=TURN_USER=$TurnUser", "--dart-define=TURN_PASS=$TurnPass" }

function Find-Tool([string]$what, [string[]]$paths) {
    foreach ($p in $paths) { if ($p -and (Test-Path $p)) { return (Resolve-Path $p | Select-Object -Last 1).Path } }
    throw "$what not found"
}
$onPath = Get-Command flutter -ErrorAction SilentlyContinue
$flutter = if ($onPath) { $onPath.Source } else { Find-Tool 'Flutter' @('C:\src\flutter\bin\flutter.bat') }

# The Firebase library (1 GB) is fetched by the build unless it is already here.
if (-not $env:FIREBASE_CPP_SDK_DIR -and (Test-Path C:\src\firebase_cpp_sdk_windows)) { $env:FIREBASE_CPP_SDK_DIR = "C:/src/firebase_cpp_sdk_windows" }

# flutter_tts needs nuget.exe (https://dist.nuget.org) on the PATH.
if (-not (Get-Command nuget -ErrorAction SilentlyContinue) -and (Test-Path C:\src\tools\nuget.exe)) { $env:Path = "C:\src\tools;$env:Path" }

Push-Location $app
try {
    if ($Only -ne 'android') {
        & $flutter build windows --release @defines
        if ($LASTEXITCODE) { throw 'Windows build failed' }
        $iscc = Find-Tool 'Inno Setup' @('C:\src\InnoSetup\ISCC.exe', "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")
        $vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
        $crt = Find-Tool 'Visual C++ runtime' @("$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT")
        & $iscc /Qp "/DAppVersion=$version" "/DCrtDir=$crt" "$app\windows\installer\naaksu.iss"
        if ($LASTEXITCODE) { throw 'Installer build failed' }
    }
    if ($Only -ne 'windows') {
        & $flutter build apk --release @defines
        if ($LASTEXITCODE) { throw 'Android build failed' }
        Copy-Item "$app\build\app\outputs\flutter-apk\app-release.apk" "$dist\Naaksu-$version.apk" -Force
    }
} finally { Pop-Location }
Get-ChildItem $dist | ForEach-Object { '{0}  {1:N1} MB' -f $_.FullName, ($_.Length / 1MB) }
