# Serve catalog reseed pack over Tailscale so Linux can curl it (no RDP file copy).
# Usage: powershell -ExecutionPolicy Bypass -File server/scripts/serve-catalog-pack-for-linux.ps1
param(
  [int]$Port = 8765,
  [string]$Pack = "$env:USERPROFILE\Desktop\lani-catalog-reseed-pack.tgz"
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Pack)) {
  & (Join-Path $PSScriptRoot 'stage-catalog-pack-for-rdp.ps1') -Dest $Pack
}

$stage = Join-Path $env:TEMP "lani-pack-serve"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item $Pack (Join-Path $stage 'lani-catalog-reseed-pack.tgz') -Force

$tsIp = (tailscale ip -4 2>$null).Trim()
if (-not $tsIp) { $tsIp = '100.88.218.37' }

Write-Host ''
Write-Host '=== PC serving pack on Tailscale ==='
Write-Host "URL: http://${tsIp}:${Port}/lani-catalog-reseed-pack.tgz"
Write-Host ''
Write-Host '=== Paste on Linux (RDP or SSH terminal) ==='
Write-Host @"

cd ~/Documents/flutterprojects/lanicenterproject/server
curl -fsSL -o /tmp/lani-catalog-reseed-pack.tgz http://${tsIp}:${Port}/lani-catalog-reseed-pack.tgz
tar xzf /tmp/lani-catalog-reseed-pack.tgz
bash RUN-RESEED-DIVERSE-CATALOG.sh

"@
Write-Host 'Press Ctrl+C to stop server when Linux download completes.'
Write-Host ''

Push-Location $stage
try {
  python -m http.server $Port --bind 0.0.0.0
} finally {
  Pop-Location
}
