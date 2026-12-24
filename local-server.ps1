# Naaksu ka server isi computer par chalata hai, testing ke liye.
#
#   .\local-server.bat              computer aur isi WiFi ke phones, dono ke liye
#   .\local-server.bat -OnlyPC      sirf isi computer par
#   .\local-server.bat -Reset       local accounts aur messages mita kar naya shuru
#   .\local-server.bat -CloseFirewall   phone ke liye di hui ijazat wapas lein
#
# Band karna: Ctrl+C, ya window band kar dein.
#
# Sab kuch local-data\ mein rehta hai (git mein nahi jata). Asli Supabase
# database ko ye kabhi nahi chhoota. Login ka code app mein khud dikh jata hai,
# email nahi jati, is liye isay internet par kabhi na kholein.
param(
    [switch]$OnlyPC,
    [switch]$Phone, # older name; phones are included anyway
    [switch]$Reset,
    [switch]$CloseFirewall,
    [int]$Port = 8080
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$data = Join-Path $root 'local-data'
$exe = Join-Path $data 'naaksu-local-server.exe'
$rule = 'Naaksu local server'

function Say([string]$text, [string]$color = 'Gray') { Write-Host "  $text" -ForegroundColor $color }
function Stop-With([string]$text) { Write-Host ''; Say $text 'Red'; Write-Host ''; exit 1 }

# Changing the firewall needs the administrator question; nothing else does.
function Invoke-Firewall([string]$script) {
    $bytes = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("`$ErrorActionPreference='Stop'; $script"))
    try { $p = Start-Process powershell -Verb RunAs -Wait -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-EncodedCommand', $bytes }
    catch { return $false }
    return $p.ExitCode -eq 0
}

Write-Host ''
Write-Host '  NAAKSU local server' -ForegroundColor Red
Write-Host ''

if ($CloseFirewall) {
    if (-not (Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue)) { Say 'Koi ijazat di hui nahi thi.'; exit 0 }
    if (Invoke-Firewall "Remove-NetFirewallRule -DisplayName '$rule'") { Say 'Firewall ki ijazat hata di.' 'Green'; exit 0 }
    Stop-With 'Ijazat nahi hati (Windows ke sawal par Yes dabana zaroori hai).'
}

$busy = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if ($busy) {
    $who = (Get-Process -Id $busy.OwningProcess -ErrorAction SilentlyContinue).Name
    if ($who -eq 'naaksu-local-server') { Stop-With 'Local server pehle se chal raha hai (doosri window dekhein).' }
    Stop-With "Port $Port par '$who' chal raha hai. Usay band karein, ya: .\local-server.bat -Port 8090"
}

New-Item -ItemType Directory -Force $data | Out-Null
if ($Reset) {
    $sure = Read-Host '  Saare LOCAL accounts aur messages mit jayenge. Pakka? (haan likhein)'
    if ($sure -ne 'haan') { Say 'Kuch nahi mitaya.'; exit 0 }
    Remove-Item (Join-Path $data 'naaksu.db*') -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $data 'blobs') -Recurse -Force -ErrorAction SilentlyContinue
    Say 'Local data saaf.' 'Green'
}

# ---- build ----
$go = (Get-Command go -ErrorAction SilentlyContinue).Source
if (-not $go -and (Test-Path 'C:\Program Files\Go\bin\go.exe')) { $go = 'C:\Program Files\Go\bin\go.exe' }
if ($go) {
    Say 'Server tayyar ho raha hai...'
    Push-Location (Join-Path $root 'server')
    try { & $go build -o $exe . } finally { Pop-Location }
    if ($LASTEXITCODE) { Stop-With 'Server ka code build nahi hua (upar error dekhein).' }
} elseif (-not (Test-Path $exe)) {
    Stop-With 'Go install nahi hai: https://go.dev/dl/'
}

# ---- settings, for this window only ----
# The real keys live in this user's environment. Without these lines a test
# could write to the production database.
foreach ($n in 'DATABASE_URL', 'SUPABASE_URL', 'SUPABASE_SERVICE_KEY', 'SMTP_PASS', 'REVIEW_LOGIN', 'FCM_CREDENTIALS_FILE') {
    Remove-Item "env:$n" -ErrorAction SilentlyContinue
}
# New terminals may miss a key that was set after they opened.
if (-not $env:GEMINI_API_KEY) { $env:GEMINI_API_KEY = [Environment]::GetEnvironmentVariable('GEMINI_API_KEY', 'User') }
$fcm = Get-ChildItem (Join-Path (Split-Path $root) 'naaksu-secrets\*firebase-adminsdk*.json') -ErrorAction SilentlyContinue | Select-Object -First 1
if ($fcm) { $env:FCM_CREDENTIALS_FILE = $fcm.FullName }

# ---- network ----
# Phones too, unless something is in the way; then this computer still works.
$listen = "127.0.0.1:$Port"
$ip = $null
$why = ''

# Anyone on the same WiFi can sign in as anyone here (the code is shown on
# screen), so each network is asked about once.
function Confirm-Network([string]$name) {
    $file = Join-Path $data 'trusted-wifi.txt'
    if ((Test-Path $file) -and ((Get-Content $file -Encoding UTF8) -contains $name)) { return $true }
    Say "WiFi: `"$name`"" 'Yellow'
    Say 'Is WiFi par jo bhi ho, is test server se jur sakta hai.'
    $answer = Read-Host '  Kya ye aap ke ghar ka / apna WiFi hai? (haan likhein)'
    if ($answer -notmatch '^\s*(haan|han|ha|yes|y)\s*$') { return $false }
    Add-Content $file $name -Encoding UTF8
    return $true
}

function Open-ForPhones {
    $net = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1
    $found = @($net.IPv4Address)[0].IPAddress
    if (-not $found) { $script:why = 'computer kisi WiFi se jura hua nahi'; return }
    if (-not (Confirm-Network $net.NetProfile.Name)) { $script:why = 'ye WiFi aap ka apna nahi'; return }
    $have = Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue | Get-NetFirewallApplicationFilter | Where-Object { $_.Program -eq $exe }
    if (-not $have) {
        Say 'Windows ijazat mangega, taake phone is server tak pohanch sake. "Yes" dabayein.' 'Yellow'
        Say '(Sirf isi server ke liye, aur sirf aap ke apne WiFi ke devices ke liye.)'
        $q = $exe.Replace("'", "''")
        $ok = Invoke-Firewall ("Get-NetFirewallRule -DisplayName '$rule' -ErrorAction SilentlyContinue | Remove-NetFirewallRule; " +
            "New-NetFirewallRule -DisplayName '$rule' -Direction Inbound -Action Allow -Protocol TCP -Program '$q' -RemoteAddress LocalSubnet -Profile Any | Out-Null")
        if (-not $ok) { $script:why = 'Windows ki ijazat nahi mili (dobara chala kar Yes dabayein)'; return }
    }
    $script:ip = $found
    $script:listen = ":$Port"
}
if (-not $OnlyPC) { Open-ForPhones }

# ---- run ----
Write-Host ''
Say 'App mein server ka pata (pehli screen par logo ko der tak dabayein):'
Say "   COMPUTER par likhein:   localhost:$Port" 'Green'
if ($ip) { Say "   PHONE:                  app khud dhoond legi (phone isi WiFi par ho), ya likhein ${ip}:$Port" 'Green' }
elseif ($why) { Say "   PHONE abhi nahi jur sakta: $why" 'Yellow' }
Write-Host ''
Say ("AI agent (Smart mode): " + $(if ($env:GEMINI_API_KEY) { 'on' } else { 'off (GEMINI_API_KEY nahi mili)' }))
Say ("Phone par push:        " + $(if ($fcm) { 'on' } else { 'off' }))
Say 'Band karne ke liye Ctrl+C'
Write-Host ''
& $exe -addr $listen -db (Join-Path $data 'naaksu.db') -blobs (Join-Path $data 'blobs') -updates (Join-Path $data 'updates') -dev=true
