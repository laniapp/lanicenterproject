# Upload catalog reseed pack to Linux and start RESEED in background (requires Tailscale SSH auth).
# Usage:
#   powershell -ExecutionPolicy Bypass -File server/scripts/run-catalog-reseed-on-linux.ps1
#   powershell -ExecutionPolicy Bypass -File server/scripts/run-catalog-reseed-on-linux.ps1 -Foreground
param(
  [string]$RemoteHost = 'adminuser@100.109.172.92',
  [string]$SshKey = "$env:USERPROFILE\.ssh\id_ed25519_lanicenter",
  [string]$RemoteRoot = '/home/adminuser/Documents/flutterprojects/lanicenterproject/server',
  [switch]$Foreground
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$pack = Join-Path $env:TEMP "lani-catalog-reseed-pack.tgz"

Write-Host '==> Build fresh catalog reseed pack'
& (Join-Path $PSScriptRoot 'pack-catalog-repair.ps1') -Out $pack
Write-Host "    pack: $([math]::Round((Get-Item $pack).Length / 1KB, 1)) KB"

Write-Host "==> Upload to $RemoteHost"
scp -i $SshKey -o IdentitiesOnly=yes $pack "${RemoteHost}:/tmp/lani-catalog-reseed-pack.tgz"

if ($Foreground) {
  $remote = @"
set -euo pipefail
cd '$RemoteRoot'
echo '==> extract reseed pack'
tar xzf /tmp/lani-catalog-reseed-pack.tgz
chmod +x RUN-RESEED-DIVERSE-CATALOG.sh scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
bash RUN-RESEED-DIVERSE-CATALOG.sh
"@
} else {
  $remote = @"
set -euo pipefail
cd '$RemoteRoot'
echo '==> extract reseed pack'
tar xzf /tmp/lani-catalog-reseed-pack.tgz
chmod +x RUN-RESEED-DIVERSE-CATALOG.sh scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
mkdir -p tmp
echo '==> starting reseed in background (log: tmp/reseed-diverse.log)'
nohup bash RUN-RESEED-DIVERSE-CATALOG.sh > tmp/reseed-diverse.log 2>&1 &
sleep 2
tail -n 15 tmp/reseed-diverse.log || true
"@
}

Write-Host '==> Run reseed on Linux'
$remote | ssh -i $SshKey -o IdentitiesOnly=yes $RemoteHost 'bash -s'

Write-Host ''
Write-Host '==> On PC: watcher auto-verifies when diversity >= 40, or run:'
Write-Host '  powershell -File server/scripts/wait-for-catalog-reseed.ps1'
Write-Host '  powershell -File server/scripts/verify-buyer-lan.ps1'
