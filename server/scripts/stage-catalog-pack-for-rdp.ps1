# Stage catalog repair pack on Desktop for Linux RDP upload.
# Usage: powershell -ExecutionPolicy Bypass -File server/scripts/stage-catalog-pack-for-rdp.ps1
param(
  [string]$Dest = "$env:USERPROFILE\Desktop\lani-catalog-reseed-pack.tgz"
)

$ErrorActionPreference = 'Stop'
$packScript = Join-Path $PSScriptRoot 'pack-catalog-repair.ps1'
& $packScript -Out $Dest

$hash = (Get-FileHash $Dest -Algorithm SHA256).Hash
$size = [math]::Round((Get-Item $Dest).Length / 1KB, 1)

Write-Host ''
Write-Host '=== Linux RDP steps ==='
Write-Host "1. Copy to Linux: $Dest ($size KB)"
Write-Host "   SHA256: $hash"
Write-Host '2. On Linux terminal:'
Write-Host '   cd ~/Documents/flutterprojects/lanicenterproject/server'
Write-Host "   tar xzf ~/Downloads/lani-catalog-reseed-pack.tgz   # adjust path after copy"
Write-Host '   bash RUN-RESEED-DIVERSE-CATALOG.sh'
Write-Host '3. After ~10 min, on PC (when API not 429):'
Write-Host '   powershell -File server/scripts/verify-catalog-repair.ps1'
Write-Host '   powershell -File server/scripts/audit-dropship-asin-diversity-api.ps1'
