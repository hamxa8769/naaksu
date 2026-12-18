# Builds the Linux server binary into deploy\ (next to install.sh).
# Oracle Cloud's free VMs are ARM (arm64); pass -Arch amd64 for Intel/AMD servers.
#
#   powershell -ExecutionPolicy Bypass -File deploy\build.ps1
param([ValidateSet('arm64', 'amd64')][string]$Arch = 'arm64')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location (Join-Path $root 'server')
try {
    $env:GOOS = 'linux'; $env:GOARCH = $Arch; $env:CGO_ENABLED = '0'
    go build -trimpath -ldflags '-s -w' -o (Join-Path $PSScriptRoot 'naaksu-server') .
    if ($LASTEXITCODE -ne 0) { throw 'go build failed' }
    Write-Host "Built deploy\naaksu-server (linux/$Arch)" -ForegroundColor Green
} finally {
    Remove-Item Env:GOOS, Env:GOARCH, Env:CGO_ENABLED -ErrorAction SilentlyContinue
    Pop-Location
}
