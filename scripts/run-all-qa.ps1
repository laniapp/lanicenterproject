# Run automated QA gates for buyer, supplier, and admin (no device required).
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts/run-all-qa.ps1
#   powershell -ExecutionPolicy Bypass -File scripts/run-all-qa.ps1 -SkipAdb
#   powershell -ExecutionPolicy Bypass -File scripts/run-all-qa.ps1 -RequireDevice
#
# -SkipAdb: code/API/surface only (never auto-runs device smokes even if ADB is online).
# -RequireDevice: fail if no device; run device smokes after code gates.
param(
  [switch]$RequireDevice,
  [switch]$SkipAdb
)

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot

Write-Host '=== Lani Center - automated QA (all apps) ==='
Write-Host ''

$failed = 0
foreach ($app in @(
    @{ Name = 'Buyer'; Script = 'lanicenter\scripts\qa-status.ps1' },
    @{ Name = 'Supplier'; Script = 'lanicenter_supplier\scripts\qa-status.ps1' },
    @{ Name = 'Admin'; Script = 'lanicenter_admin\scripts\qa-status.ps1' }
  )) {
  Write-Host "--- $($app.Name) ---"
  $scriptPath = Join-Path $Root $app.Script
  if ($RequireDevice -and -not $SkipAdb) {
    & powershell -ExecutionPolicy Bypass -File $scriptPath
  } else {
    & powershell -ExecutionPolicy Bypass -File $scriptPath -SkipAdb
  }
  if ($LASTEXITCODE -ne 0) { $failed++ }
  Write-Host ''
}

if ($failed -gt 0) {
  Write-Host "Summary: $failed app(s) failed automated gates."
  exit 1
}

Write-Host '--- Public surfaces ---'
& powershell -ExecutionPolicy Bypass -File (Join-Path $Root 'scripts\surface-download-smoke.ps1')
if ($LASTEXITCODE -ne 0) { $failed++ }
Write-Host ''

if ($failed -gt 0) {
  Write-Host "Summary: $($failed) gate(s) failed (includes surface smoke)."
  exit 1
}

if ($SkipAdb) {
  Write-Host 'Summary: all code/API/surface gates passed (-SkipAdb: device smokes skipped).'
  exit 0
}

$hasDevice = $false
adb devices | Select-Object -Skip 1 | ForEach-Object {
  if ($_ -match '\tdevice$') { $hasDevice = $true }
}

if ($RequireDevice -or $hasDevice) {
  if (-not $hasDevice) {
    Write-Host 'Summary: -RequireDevice set but no ADB device online.'
    exit 1
  }
  Write-Host '--- Device smokes (all apps) ---'
  & powershell -ExecutionPolicy Bypass -File (Join-Path $Root 'scripts\run-device-qa-all.ps1')
  if ($LASTEXITCODE -ne 0) { exit 1 }
  Write-Host ''
  Write-Host 'Summary: all gates passed including device smokes. Finish manual feel-check in lanicenter/docs/qa-buyer-checklist.md.'
} else {
  Write-Host 'Summary: all code/API gates passed. Device QA pending - plug in phone or run with -RequireDevice.'
}
exit 0
