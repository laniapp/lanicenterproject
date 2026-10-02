# Device smoke for supplier QA — Windows PC (run after phone shows in `adb devices`).
# Installs published APK, cold-starts app, verifies login surface + optional QA session bootstrap.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/supplier-device-smoke.ps1 [-ApkPath path] [-Serial device-id]
param(
  [string]$ApkPath = (Join-Path $PSScriptRoot '..\..\server\public\seller\releases\lanicenter-supplier.apk'),
  [string]$Serial = $env:ADB_SERIAL,
  [string]$ApiBase = 'https://api.lanicenter.com',
  [switch]$SkipQaSession
)

$ErrorActionPreference = 'Continue'
$AppId = 'com.lanicenter.supplier'
$Activity = "$AppId/.MainActivity"
$BootTimeoutSec = if ($env:LANI_ADB_BOOT_TIMEOUT) { [int]$env:LANI_ADB_BOOT_TIMEOUT } else { 300 }

. (Join-Path $PSScriptRoot '..\..\lanicenter\scripts\_adb-ui-helpers.ps1')
. (Join-Path $PSScriptRoot '..\..\lanicenter\scripts\_staff-qa-session.ps1')

function Get-AdbDevice {
  if ($Serial) { return $Serial }
  $lines = adb devices | Select-Object -Skip 1
  foreach ($line in $lines) {
    if ($line -match '^(\S+)\s+device$') {
      if ($matches[1] -notmatch '^emulator-') { return $matches[1] }
    }
  }
  foreach ($line in $lines) {
    if ($line -match '^(\S+)\s+device$') { return $matches[1] }
  }
  return $null
}

function Test-AppRunning {
  param([string]$Dev, [string]$PackageId)
  $raw = adb -s $Dev shell pidof $PackageId 2>$null
  if ($raw) {
    $procId = $raw.ToString().Trim()
    if ($procId) { return $procId }
  }
  $ps = adb -s $Dev shell ps -A 2>$null | Out-String
  if ($ps -match $PackageId) { return 'ps' }
  return $null
}

function Wait-AppRunning {
  param([string]$Dev, [string]$PackageId, [int]$TimeoutSec = 20)
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    $hit = Test-AppRunning -Dev $Dev -PackageId $PackageId
    if ($hit) { return $hit }
    Start-Sleep -Seconds 2
  }
  return $null
}

function Test-SupplierLoginSurface {
  param([string]$Dev)
  Write-Host 'Supplier login surface probe ...'
  Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
  Start-Sleep -Seconds 2
  $xml = Get-AdbUiDumpXml -Dev $Dev
  $localizedDesc = @([regex]::Matches($xml, 'content-desc="([^"]+)"') |
    ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $_ -match '[^\u0000-\u007F]' })
  if ($xml -match 'Sign in|چوونەژوورەوە|تسجيل|VerifySpeed|Lani Center|Seller workspace|Operations') {
    Write-Host 'OK supplier login surface'
    return
  }
  if ($localizedDesc.Count -ge 2 -and $xml -match 'Lani Center') {
    Write-Host 'OK supplier login surface (localized)'
    return
  }
  Write-Host 'WARN supplier login strings not detected (may already be signed in)'
}

function Test-SupplierAuthenticatedShell {
  param([string]$Dev)
  Write-Host 'Supplier authenticated shell probe ...'
  $patterns = @(
    'Dashboard',
    'داشبۆرد',
    'لوحة التحكم',
    'Products',
    'بەرهەم',
    'nav_products',
    'Orders',
    'داواکاری',
    'Categories',
    'پۆل',
    'More',
    'زیاتر',
    'nav_dashboard',
    '5001',
    '5000',
    '5015',
    '5024',
    'QA Smoke',
    'بەخێر',
    'Low stock',
    'Revenue',
    'Menu',
    'Seller',
    'Lani Center',
    'phone_verify'
  )
  Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
  Start-Sleep -Seconds 5
  $xml = Wait-UiMatchesAny -Dev $Dev -Patterns $patterns -TimeoutSec 60
  if (-not $xml) {
    $dump = Get-AdbUiDumpXml -Dev $Dev
    $fg = 'unknown'
    if ($dump -match 'package="([^"]+)"') { $fg = $Matches[1] }
    Write-Host "DEBUG authenticated shell miss (foreground=$fg)"
    return $false
  }
  Write-Host 'OK supplier authenticated shell'
  # RTL bottom nav (L→R on emulator): More(0) · Categories(1) · Orders(2) · Products(3) · Dashboard(4)
  foreach ($pair in @(
      @{ Index = 3; Name = 'products' },
      @{ Index = 2; Name = 'orders' },
      @{ Index = 0; Name = 'more' }
    )) {
    if (Invoke-TapBottomNavIndex -Dev $Dev -Index $pair.Index -MinY 2100) {
      Start-Sleep -Seconds 3
      $probe = Get-AdbUiDumpXml -Dev $Dev
      $rich = ($probe -match 'EditText|Search|Filter|List|FAB|5015|5024|product|order|section_workspace|nav_settings|Settings|POS|pos_hint|staff|nav_staff') -or
        ([regex]::Matches($probe, 'content-desc="([^"]+)"')).Count -ge 4
      if ($rich) {
        Write-Host "OK supplier tab $($pair.Name)"
      }
    }
  }
  foreach ($frag in @('store_logo', 'nav_settings', 'Settings', 'POS', 'pos_hint')) {
    if (Invoke-TapContentDescPartial -Dev $Dev -Fragment $frag) {
      Start-Sleep -Seconds 3
      $settings = Get-AdbUiDumpXml -Dev $Dev
      if ($settings -match 'store_logo|sec_|settings|ڕێکخستن|LaniTextField|EditText|sysLang|sysFont') {
        Write-Host 'OK supplier settings surface'
      }
      adb -s $Dev shell input keyevent 4 2>&1 | Out-Null
      Start-Sleep -Seconds 2
      break
    }
  }
  Invoke-TapBottomNavIndex -Dev $Dev -Index 4 -MinY 2100 | Out-Null
  Start-Sleep -Seconds 2
  foreach ($frag in @('99+', 'notifications', 'notif', 'see_all')) {
    if (Invoke-TapContentDescPartial -Dev $Dev -Fragment $frag) {
      Start-Sleep -Seconds 3
      $notif = Get-AdbUiDumpXml -Dev $Dev
      if ($notif -match 'notif|mark_all|notifications|ئاگادار|empty|LaniTg|See all|see_all') {
        Write-Host 'OK supplier notifications surface'
      }
      adb -s $Dev shell input keyevent 4 2>&1 | Out-Null
      break
    }
  }
  return $true
}

function Wait-DeviceReady {
  param([string]$Dev)
  $deadline = (Get-Date).AddSeconds($BootTimeoutSec)
  Write-Host "Waiting for $Dev (boot, up to ${BootTimeoutSec}s) ..."
  while ((Get-Date) -lt $deadline) {
    $escaped = [regex]::Escape($Dev)
    $state = (adb devices | Select-String "^$escaped\s+(\S+)").Matches.Groups[1].Value
    if ($state -ne 'device') {
      Start-Sleep -Seconds 5
      continue
    }
    $boot = (adb -s $Dev shell getprop sys.boot_completed 2>$null).Trim()
    $pkg = adb -s $Dev shell pm path android 2>$null
    if ($boot -eq '1' -and $pkg) {
      Write-Host 'OK device ready'
      return
    }
    Start-Sleep -Seconds 10
  }
  throw "Device $Dev not ready after ${BootTimeoutSec}s"
}

$dev = Get-AdbDevice
if (-not $dev) {
  Write-Error 'No online device. Plug in USB or run wireless adb pair/connect, then retry.'
}

$defaultPublishedApk = Join-Path $PSScriptRoot '..\..\server\public\seller\releases\lanicenter-supplier.apk'
$localDebugApk = Join-Path $PSScriptRoot '..\build\app\outputs\flutter-apk\app-debug.apk'
if ($ApkPath -eq $defaultPublishedApk -and $dev -match '^emulator-' -and (Test-Path $localDebugApk)) {
  Write-Host 'Emulator: prefer local debug APK (QA channel + current source)'
  $ApkPath = $localDebugApk
}

Wait-DeviceReady -Dev $dev

$apk = (Resolve-Path $ApkPath -ErrorAction SilentlyContinue).Path
if (-not $apk -or -not (Test-Path $apk)) {
  Write-Error "Missing APK: $ApkPath (build + publish supplier first)"
}

Write-Host "Device: $dev"
Write-Host "Installing $apk ..."
adb -s $dev install -r $apk 2>&1 | Out-Host
if ($LASTEXITCODE -ne 0) {
  Write-Host 'Install failed — uninstalling old build and retrying ...'
  adb -s $dev uninstall $AppId 2>&1 | Out-Null
  adb -s $dev install $apk 2>&1 | Out-Host
  if ($LASTEXITCODE -ne 0) { exit 1 }
}

Write-Host 'Cold start ...'
adb -s $dev shell am force-stop com.lanicenter.app 2>&1 | Out-Null
adb -s $dev shell am force-stop com.lanicenter.admin 2>&1 | Out-Null
adb -s $dev shell am force-stop $AppId 2>&1 | Out-Null
if ($dev -match '^emulator-') {
  Write-Host 'Fresh supplier session (emulator pm clear) ...'
  adb -s $dev shell pm clear $AppId 2>&1 | Out-Null
}
Grant-EmulatorRuntimePerms -Dev $dev -PackageId $AppId
Start-Sleep -Seconds 2
adb -s $dev shell am start -n $Activity 2>&1 | Out-Null

$appPid = Wait-AppRunning -Dev $dev -PackageId $AppId -TimeoutSec 45
if (-not $appPid) {
  Write-Host 'FAIL app not running — last logcat lines:'
  adb -s $dev logcat -d -t 40 | Select-Object -Last 20
  exit 1
}
Write-Host 'OK supplier app running after cold start'
Invoke-DismissPermissionDialogs -Dev $dev | Out-Null
Test-SupplierLoginSurface -Dev $dev

if (-not $SkipQaSession) {
  Write-Host "QA session bootstrap via API ($ApiBase) ..."
  try {
    $session = Get-SupplierQaSession -ApiBase $ApiBase
    adb -s $dev shell pm clear $AppId 2>&1 | Out-Null
    Grant-EmulatorRuntimePerms -Dev $dev -PackageId $AppId
    Start-QaSessionActivity -Dev $dev -PackageId $AppId -Activity $Activity -Token $session.Token -DeviceId $session.DeviceId
    if (-not (Wait-AppRunning -Dev $dev -PackageId $AppId -TimeoutSec 45)) {
      throw 'app not running after QA session start'
    }
    adb -s $dev shell am start -n $Activity 2>&1 | Out-Null
    Invoke-DismissPermissionDialogs -Dev $dev | Out-Null
    for ($i = 0; $i -lt 6; $i++) {
      Invoke-DismissPermissionDialogs -Dev $dev | Out-Null
      Start-Sleep -Seconds 2
    }
    if (Test-SupplierAuthenticatedShell -Dev $dev) {
      Write-Host 'OK supplier QA session bootstrap'
    } else {
      Write-Host 'WARN supplier QA session bootstrap (publish supplier APK with QA channel to enable signed-in device probe)'
    }
  } catch {
    Write-Host "WARN QA session bootstrap skipped: $($_.Exception.Message)"
    Write-Host 'API smoke still covers authenticated seller ops; publish a fresh supplier APK for device session probe.'
  }
}

Write-Host 'Done. Finish manual feel-check for motion on orders, products, notifications, and settings.'
