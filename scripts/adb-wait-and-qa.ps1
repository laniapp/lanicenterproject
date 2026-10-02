# Wait for an ADB device then run full QA including device smokes.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/adb-wait-and-qa.ps1 [-PollSec 5] [-TimeoutMin 60]
param(
  [int]$PollSec = 5,
  [int]$TimeoutMin = 60
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$deadline = (Get-Date).AddMinutes($TimeoutMin)

Write-Host "Waiting for ADB device (up to ${TimeoutMin} min, poll ${PollSec}s) ..."
Write-Host 'Enable USB debugging or wireless pair on phone, then plug in / connect.'
Write-Host ''

while ((Get-Date) -lt $deadline) {
  adb start-server 2>$null | Out-Null
  $dev = adb devices | Select-String '^\S+\s+device$' | ForEach-Object { ($_ -split '\s+')[0] } | Select-Object -First 1
  if ($dev) {
    Write-Host "Device online: $dev"
    Write-Host ''
    & powershell -ExecutionPolicy Bypass -File (Join-Path $Root 'scripts\run-all-qa.ps1')
    exit $LASTEXITCODE
  }
  Start-Sleep -Seconds $PollSec
}

Write-Host "Timeout: no device after ${TimeoutMin} min."
exit 1
