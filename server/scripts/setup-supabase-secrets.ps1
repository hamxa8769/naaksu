# Saves the Naaksu server's Supabase secrets as Windows user environment
# variables (DATABASE_URL, SUPABASE_URL, SUPABASE_SERVICE_KEY).
#
# Nothing is printed or written to a file: values go straight into your
# Windows user settings. Run it yourself in PowerShell:
#
#   powershell -ExecutionPolicy Bypass -File server\scripts\setup-supabase-secrets.ps1 -ProjectRef <your-project-ref>

param(
    [Parameter(Mandatory = $true)][string]$ProjectRef
)

$ErrorActionPreference = 'Stop'
if ($ProjectRef -notmatch '^[a-z0-9]{20}$') { throw "ProjectRef looks wrong: $ProjectRef" }

Write-Host ''
Write-Host '== Naaksu: Supabase secrets ==' -ForegroundColor Cyan

# 1. A new random password for the server's database role (64 hex chars, URL-safe).
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$password = -join ($bytes | ForEach-Object { $_.ToString('x2') })
Set-Clipboard -Value "alter role naaksu_server with password '$password';"

Write-Host ''
Write-Host '1) Server ka database password bana kar clipboard mein copy kar diya hai.'
Write-Host '   Supabase -> SQL Editor -> New query -> Ctrl+V -> Run'
Read-Host '   "Success" aa jaye to yahan Enter dabayein'
Set-Clipboard -Value ' '   # clear the clipboard

# 2. Connection string from the dashboard (Connect -> Session pooler).
Write-Host ''
Write-Host '2) Supabase -> upar "Connect" -> "Session pooler" wali string copy karein.'
$conn = (Read-Host '   Yahan paste karein').Trim()
if ($conn -notmatch "^postgres(ql)?://postgres\.$ProjectRef(:[^@]*)?@[^/]+:5432/postgres") {
    throw 'Ye Session pooler string nahi lagti (port 5432, user postgres.<ref>). Dobara copy karein.'
}
$dbUrl = $conn -replace "^postgres(ql)?://postgres\.$ProjectRef(:[^@]*)?@", "postgresql://naaksu_server.${ProjectRef}:$password@"
if ($dbUrl -notmatch '\?') { $dbUrl += '?sslmode=require' }

# 3. The service_role key (Project Settings -> API Keys -> secret).
Write-Host ''
Write-Host '3) Project Settings -> API Keys -> "service_role" (secret) key copy karein.'
$secure = Read-Host '   Yahan paste karein (screen par nahi dikhegi)' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try { $serviceKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr).Trim() }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
if ($serviceKey.Length -lt 30) { throw 'Key bohat chhoti hai; poori key copy karein.' }

[Environment]::SetEnvironmentVariable('DATABASE_URL', $dbUrl, 'User')
[Environment]::SetEnvironmentVariable('SUPABASE_URL', "https://$ProjectRef.supabase.co", 'User')
[Environment]::SetEnvironmentVariable('SUPABASE_SERVICE_KEY', $serviceKey, 'User')
Remove-Variable password, dbUrl, conn, serviceKey, secure -ErrorAction SilentlyContinue

Write-Host ''
Write-Host 'Ho gaya: DATABASE_URL, SUPABASE_URL aur SUPABASE_SERVICE_KEY save ho gaye.' -ForegroundColor Green
Write-Host 'Naye PowerShell windows mein ye khud mil jayenge.'
