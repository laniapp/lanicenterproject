# Run device smoke for all three Lani apps when a phone is on ADB.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/run-device-qa-all.ps1 [-Serial device-id]
param([string]$Serial = $env:ADB_SERIAL)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if ($Serial) { $env:ADB_SERIAL = $Serial }

$dev = adb devices | Select-String '^\S+\s+device$' | ForEach-Object { ($_ -split '\s+')[0] } | Select-Object -First 1
if (-not $dev) {
  Write-Error 'No online device. Plug in USB or run: adb pair / adb connect, then retry.'
}

Write-Host "=== Lani device QA (all apps) on $dev ==="
Write-Host ''

$failed = 0
$steps = @(
  @{ Name = 'Buyer'; Script = 'lanicenter\scripts\buyer-device-smoke.ps1' },
  @{ Name = 'Supplier'; Script = 'lanicenter_supplier\scripts\supplier-device-smoke.ps1' },
  @{ Name = 'Admin'; Script = 'lanicenter_admin\scripts\admin-device-smoke.ps1' }
)

foreach ($step in $steps) {
  Write-Host "--- $($step.Name) ---"
  $path = Join-Path $Root $step.Script
  if (-not (Test-Path $path)) {
    Write-Host "SKIP missing $path"
    $failed++
    continue
  }
  & powershell -ExecutionPolicy Bypass -File $path
  if ($LASTEXITCODE -ne 0) { $failed++ }
  Write-Host ''
  if ($step.Name -ne 'Admin') { Start-Sleep -Seconds 3 }
}

if ($failed -gt 0) {
  Write-Host "Summary: $failed device smoke(s) failed."
  exit 1
}

Write-Host 'Summary: all device smokes passed. Finish manual checklist rows in lanicenter/docs/qa-buyer-checklist.md.'
exit 0
