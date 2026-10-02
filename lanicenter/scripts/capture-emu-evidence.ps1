# Capture signed-in supplier/admin tab screencaps on emulator (Windows).
# Usage: powershell -ExecutionPolicy Bypass -File scripts/capture-emu-evidence.ps1 [-Serial emulator-5554] [-OutDir path]
param(
  [string]$Serial = $env:ADB_SERIAL,
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$OutDir = (Join-Path $PSScriptRoot '..\docs\qa-evidence\emu-motion-2026-09-01')
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '_adb-ui-helpers.ps1')
. (Join-Path $PSScriptRoot '_staff-qa-session.ps1')

function Get-AdbDevice {
  if ($Serial) { return $Serial }
  foreach ($line in (adb devices | Select-Object -Skip 1)) {
    if ($line -match '^(\S+)\s+device$') { return $matches[1] }
  }
  return $null
}

function Save-Screencap {
  param([string]$Dev, [string]$Name)
  New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
  $path = Join-Path $OutDir $Name
  cmd /c "adb -s $Dev exec-out screencap -p > `"$path`""
  $len = (Get-Item $path).Length
  if ($len -lt 1000) { throw "Screencap too small: $Name ($len bytes)" }
  Write-Host "OK $Name ($len bytes)"
}

function Capture-SupplierTabs {
  param([string]$Dev)
  $session = Get-SupplierQaSession -ApiBase $ApiBase
  adb -s $Dev shell pm clear com.lanicenter.supplier 2>&1 | Out-Null
  Grant-EmulatorRuntimePerms -Dev $Dev -PackageId 'com.lanicenter.supplier'
  Start-QaSessionActivity -Dev $Dev -PackageId 'com.lanicenter.supplier' `
    -Activity 'com.lanicenter.supplier/.MainActivity' -Token $session.Token
  adb -s $Dev shell am start -n 'com.lanicenter.supplier/.MainActivity' 2>&1 | Out-Null
  for ($i = 0; $i -lt 6; $i++) {
    Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
    Start-Sleep -Seconds 2
  }
  $null = Wait-UiMatchesAny -Dev $Dev -Patterns @('5015', '5024', 'Dashboard', 'داشبۆرد', 'QA Smoke') -TimeoutSec 45
  Save-Screencap -Dev $Dev -Name 'supplier-dashboard.png'
  foreach ($pair in @(
      @{ Index = 3; File = 'supplier-products.png' },
      @{ Index = 2; File = 'supplier-orders.png' },
      @{ Index = 0; File = 'supplier-more.png' }
    )) {
    if (Invoke-TapBottomNavIndex -Dev $Dev -Index $pair.Index -MinY 2100) {
      Start-Sleep -Seconds 4
      Save-Screencap -Dev $Dev -Name $pair.File
    }
  }
}

function Capture-AdminTabs {
  param([string]$Dev)
  $session = Get-AdminQaSession -ApiBase $ApiBase
  adb -s $Dev shell pm clear com.lanicenter.admin 2>&1 | Out-Null
  Grant-EmulatorRuntimePerms -Dev $Dev -PackageId 'com.lanicenter.admin'
  Start-QaSessionActivity -Dev $Dev -PackageId 'com.lanicenter.admin' `
    -Activity 'com.lanicenter.admin/.MainActivity' -Token $session.Token
  Start-Sleep -Seconds 6
  Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
  $null = Wait-UiMatchesAny -Dev $Dev -Patterns @('Dashboard', 'داشبۆرد', 'Needs') -TimeoutSec 30
  Save-Screencap -Dev $Dev -Name 'admin-dashboard.png'
  # Admin bottom nav L→R: More(0) · Suppliers(1) · Orders(2) · Dashboard(3)
  foreach ($pair in @(
      @{ Index = 2; File = 'admin-orders.png' },
      @{ Index = 1; File = 'admin-suppliers-list.png' }
    )) {
    if (Invoke-TapBottomNavIndex -Dev $Dev -Index $pair.Index) {
      Start-Sleep -Seconds 4
      Save-Screencap -Dev $Dev -Name $pair.File
    }
  }
}

$dev = Get-AdbDevice
if (-not $dev) { throw 'No adb device. Connect emulator or USB phone first.' }
Write-Host "Device: $dev"
Write-Host "Output: $OutDir"
Capture-SupplierTabs -Dev $dev
Capture-AdminTabs -Dev $dev
Write-Host 'Done. Review PNGs under docs/qa-evidence/'
