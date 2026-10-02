# Pack catalog repair files for manual Linux RDP upload (when PC SSH blocked).
# Creates _catalog_repair_pack.tgz in repo root — copy to Linux and extract under server/
param(
  [string]$Out = ''
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (-not $Out) { $Out = Join-Path $repoRoot '_catalog_repair_pack.tgz' }
$root = Join-Path $PSScriptRoot '..'
$stage = Join-Path $env:TEMP "lani-catalog-repair-$([guid]::NewGuid().ToString('N').Substring(0,8))"
New-Item -ItemType Directory -Force -Path (Join-Path $stage 'scripts') | Out-Null

$files = @(
  'scripts/asin-titles.json',
  'scripts/repair-dropship-titles-bulk.mjs',
  'scripts/fix-dropship-titles-from-asin.mjs',
  'scripts/localize-demo-titles.mjs',
  'scripts/remirror-dropship-images.mjs',
  'scripts/repair-amazon-images.mjs',
  'scripts/seed-asin-bulk.mjs',
  'scripts/seed-real-marketplace-catalog.mjs',
  'scripts/data/real-marketplace-urls.json',
  'scripts/attach-demo-product-videos.mjs',
  'scripts/build-diverse-asin-pool.mjs',
  'scripts/wipe-lani-dropship-catalog.mjs',
  'scripts/RESEED-DIVERSE-CATALOG-LINUX.sh',
  'scripts/data/asin-curated-titles.json',
  'scripts/data/asin-bulk-catalog.json',
  'scripts/_audit-upload-coverage.mjs',
  'scripts/_audit-catalog-quality.mjs',
  'scripts/repair-unsigned-dropship-media.mjs',
  'scripts/CATALOG-REPAIR-LINUX.sh',
  'scripts/verify-diversity-gate.ps1',
  'docs/catalog-ship-gate.md'
)

foreach ($rel in $files) {
  $src = Join-Path $root $rel
  if (-not (Test-Path $src)) { Write-Warning "missing $rel"; continue }
  $dest = Join-Path $stage $rel
  $destDir = Split-Path $dest -Parent
  if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }
  Copy-Item $src $dest -Force
}

@'
#!/usr/bin/env bash
# After extracting _catalog_repair_pack.tgz into server/ on Linux:
set -euo pipefail
cd "$(dirname "$0")"
chmod +x scripts/CATALOG-REPAIR-LINUX.sh scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
bash scripts/RESEED-DIVERSE-CATALOG-LINUX.sh
'@ -replace "`r`n", "`n" | Set-Content (Join-Path $stage 'RUN-RESEED-DIVERSE-CATALOG.sh') -Encoding utf8NoBOM

@'
#!/usr/bin/env bash
# Title-only repair (skip re-seed) — use when catalog already diverse.
set -euo pipefail
cd "$(dirname "$0")"
chmod +x scripts/CATALOG-REPAIR-LINUX.sh
bash scripts/CATALOG-REPAIR-LINUX.sh
'@ -replace "`r`n", "`n" | Set-Content (Join-Path $stage 'RUN-CATALOG-REPAIR.sh') -Encoding utf8NoBOM

if (Test-Path $Out) { Remove-Item $Out -Force }
Push-Location $stage
tar -czf $Out .
Pop-Location
Remove-Item -Recurse -Force $stage

Write-Host "packed -> $Out"
Write-Host "Linux RDP: copy to server/, then:"
Write-Host "  cd ~/Documents/flutterprojects/lanicenterproject/server"
Write-Host "  tar xzf /path/to/_catalog_repair_pack.tgz"
Write-Host "  bash RUN-RESEED-DIVERSE-CATALOG.sh    # full 50-ASIN re-seed (recommended)"
Write-Host "  bash RUN-CATALOG-REPAIR.sh            # titles/localize only"
