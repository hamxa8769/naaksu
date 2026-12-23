# Builds the Windows installer and the Android APK into dist\.
#   powershell -ExecutionPolicy Bypass -File app\tool\build_installers.ps1
#   ... -Only windows | android     -Server https://your.domain
# Needs: Flutter, VS Build Tools (C++ and ATL), nuget.exe, Inno Setup 6, and for Android a JDK 21
# and the Android SDK (flutter config --android-sdk / --jdk-dir).
param(
    [string]$Server = 'https://naaksu.duckdns.org',
    [ValidateSet('all', 'windows', 'android')][string]$Only = 'all',
    [string]$TurnUrl = '', [string]$TurnUser = '', [string]$TurnPass = '',
    # In-app update: what is new (shown in the app), and the oldest build still allowed.
    [string]$NotesUr = 'Naye features aur behtari', [string]$NotesEn = 'New features and fixes', [int]$MinBuild = 0
    , [switch]$PublishLocal  # also copy into local-data\updates, for apps connected to local-server
)
$ErrorActionPreference = 'Stop'
$app = Split-Path $PSScriptRoot
$dist = Join-Path (Split-Path $app) 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$m = (Select-String -Path "$app\pubspec.yaml" -Pattern '^version:\s*([\d.]+)\+(\d+)').Matches[0]
$version = $m.Groups[1].Value
$build = [int]$m.Groups[2].Value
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
        # -P sideload=true: this APK may install its own updates (Play builds may not).
        & $flutter build apk --release @defines --android-project-arg sideload=true
        if ($LASTEXITCODE) { throw 'Android build failed' }
        Copy-Item "$app\build\app\outputs\flutter-apk\app-release.apk" "$dist\Naaksu-$version.apk" -Force
    }
} finally { Pop-Location }

# latest.json for in-app updates: copy it and the installers to the server's
# updates directory (see server/updates.go). Bump "version: x.y.z+BUILD" in
# pubspec.yaml before every release: the app updates when BUILD is higher.
$files = @{}; $sums = @{}
foreach ($p in @(@('android', "Naaksu-$version.apk"), @('windows', "Naaksu-Setup-$version.exe"))) {
    $path = Join-Path $dist $p[1]
    if (Test-Path $path) {
        $files[$p[0]] = $p[1]
        $sums[$p[0]] = (Get-FileHash -Algorithm SHA256 $path).Hash.ToLower()
    }
}
$latest = [ordered]@{ version = $version; build = $build; min = $MinBuild; notes = @{ ur = $NotesUr; en = $NotesEn }; files = $files; sha256 = $sums }
$latest | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 (Join-Path $dist 'latest.json')
Get-ChildItem $dist | ForEach-Object { '{0}  {1:N1} MB' -f $_.FullName, ($_.Length / 1MB) }

if ($PublishLocal) {
    $updates = Join-Path (Split-Path $app) 'local-data\updates'
    New-Item -ItemType Directory -Force $updates | Out-Null
    foreach ($f in @('latest.json') + @($files.Values)) { Copy-Item (Join-Path $dist $f) $updates -Force }
    "Published to ${updates}: apps connected to local-server see the update."
}
