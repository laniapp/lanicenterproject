# Device smoke for admin QA — Windows PC (run after phone shows in `adb devices`).
# Installs published APK, cold-starts app, verifies login surface + optional QA session bootstrap.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/admin-device-smoke.ps1 [-ApkPath path] [-Serial device-id]
param(
  [string]$ApkPath = (Join-Path $PSScriptRoot '..\..\server\public\staff\releases\lanicenter-admin.apk'),
  [string]$Serial = $env:ADB_SERIAL,
  [string]$ApiBase = 'https://api.lanicenter.com',
  [switch]$SkipQaSession
)

$ErrorActionPreference = 'Continue'
$AppId = 'com.lanicenter.admin'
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

function Wait-AppRunning {
  param([string]$Dev, [string]$PackageId, [int]$TimeoutSec = 20)
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    $raw = adb -s $Dev shell pidof $PackageId 2>$null
    if ($raw) {
      $procId = $raw.ToString().Trim()
      if ($procId) { return $procId }
    }
    Start-Sleep -Seconds 2
  }
  return $null
}

function Test-AdminLoginSurface {
  param([string]$Dev)
  Write-Host 'Admin login surface probe ...'
  Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
  Start-Sleep -Seconds 2
  $xml = Get-AdbUiDumpXml -Dev $Dev
  $localizedDesc = @([regex]::Matches($xml, 'content-desc="([^"]+)"') |
    ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $_ -match '[^\u0000-\u007F]' })
  if ($xml -match 'Sign in|Continue|چوونەژوورەوە|تسجيل|VerifySpeed|Lani Center|Operations|Staff|Marketplace') {
    Write-Host 'OK admin login surface'
    return
  }
  if ($localizedDesc.Count -ge 2 -and $xml -match 'Lani Center') {
    Write-Host 'OK admin login surface (localized)'
    return
  }
  Write-Host 'WARN admin login strings not detected (may already be signed in)'
}

function Test-AdminAuthenticatedShell {
  param([string]$Dev)
  Write-Host 'Admin authenticated shell probe ...'
  $patterns = @(
    'Dashboard',
    'داشبۆرد',
    'Organizations',
    'فرۆشیار',
    'Dropship',
    'Orders',
    'داواکاری',
    'داواکارییەکان',
    'Operations',
    'Monetization',
    'Menu',
    'Refresh',
    'Suppliers',
    'Settlements',
    'زیاتر',
    'More',
    'Lani Center'
  )
  $xml = Wait-UiMatchesAny -Dev $Dev -Patterns $patterns -TimeoutSec 30
  if (-not $xml) {
    return $false
  }
  Write-Host 'OK admin authenticated shell'
  # Bottom nav: Dashboard(0) · Orders(1) · Suppliers(2) · More(3)
  foreach ($pair in @(
      @{ Index = 1; Name = 'orders' },
      @{ Index = 2; Name = 'suppliers' }
    )) {
    if (Invoke-TapBottomNavIndex -Dev $Dev -Index $pair.Index) {
      Start-Sleep -Seconds 3
      $probe = Get-AdbUiDumpXml -Dev $Dev
      if (([regex]::Matches($probe, 'content-desc="([^"]+)"')).Count -ge 4) {
        Write-Host "OK admin tab $($pair.Name)"
      }
    }
  }
  return $true
}

function Test-AdminDropshipViaQaRoute {
  param(
    [string]$Dev,
    [string]$Token,
    [string]$DeviceId
  )
  Write-Host 'Admin dropship via QA route (/dropship) ...'
  Start-QaSessionActivity -Dev $Dev -PackageId $AppId -Activity $Activity `
    -Token $Token -DeviceId $DeviceId -Route '/dropship'
  if (-not (Wait-AppRunning -Dev $Dev -PackageId $AppId -TimeoutSec 45)) {
    Write-Host 'WARN dropship route: app not running'
    return
  }
  Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
  $ds = Wait-UiMatchesAny -Dev $Dev -Patterns @(
    'Explore', 'Catalog', 'Jobs', 'گەڕان', 'Process', 'Dropship',
    'دروپ', 'دروب', 'AMAZON', 'Source', 'AliExpress', 'store_amazon'
  ) -TimeoutSec 25
  if ($ds) {
    Write-Host 'OK admin dropship surface'
  } else {
    Write-Host 'WARN admin dropship surface not confirmed'
  }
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

$defaultPublishedApk = Join-Path $PSScriptRoot '..\..\server\public\staff\releases\lanicenter-admin.apk'
$localDebugApk = Join-Path $PSScriptRoot '..\build\app\outputs\flutter-apk\app-debug.apk'
if ($ApkPath -eq $defaultPublishedApk -and $dev -match '^emulator-' -and (Test-Path $localDebugApk)) {
  Write-Host 'Emulator: prefer local debug APK (QA channel + current source)'
  $ApkPath = $localDebugApk
}

Wait-DeviceReady -Dev $dev

$apk = (Resolve-Path $ApkPath -ErrorAction SilentlyContinue).Path
if (-not $apk -or -not (Test-Path $apk)) {
  Write-Error "Missing APK: $ApkPath (build + publish admin first)"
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
adb -s $dev shell am force-stop com.lanicenter.supplier 2>&1 | Out-Null
adb -s $dev shell am force-stop $AppId 2>&1 | Out-Null
if ($dev -match '^emulator-') {
  Write-Host 'Fresh admin session (emulator pm clear) ...'
  adb -s $dev shell pm clear $AppId 2>&1 | Out-Null
}
Grant-EmulatorRuntimePerms -Dev $dev -PackageId $AppId
Start-Sleep -Seconds 2
adb -s $dev shell am start -n $Activity -a android.intent.action.MAIN -c android.intent.category.LAUNCHER 2>&1 | Out-Null

$appPid = Wait-AppRunning -Dev $dev -PackageId $AppId -TimeoutSec 20
if ($appPid) {
  Write-Host 'OK admin app running after cold start'
  Invoke-DismissPermissionDialogs -Dev $dev | Out-Null
  Test-AdminLoginSurface -Dev $dev
} else {
  Write-Host 'FAIL app not running — last logcat lines:'
  adb -s $dev logcat -d -t 40 | Select-Object -Last 20
  exit 1
}

if (-not $SkipQaSession) {
  Write-Host "QA session bootstrap via API ($ApiBase) ..."
  try {
    $session = Get-AdminQaSession -ApiBase $ApiBase
    adb -s $dev shell pm clear $AppId 2>&1 | Out-Null
    Grant-EmulatorRuntimePerms -Dev $dev -PackageId $AppId
    Start-QaSessionActivity -Dev $dev -PackageId $AppId -Activity $Activity -Token $session.Token -DeviceId $session.DeviceId
    if (-not (Wait-AppRunning -Dev $dev -PackageId $AppId -TimeoutSec 45)) {
      throw 'app not running after QA session start'
    }
    Invoke-DismissPermissionDialogs -Dev $dev | Out-Null
    # Kurdish UI + first paint can take a beat after QA token inject.
    Start-Sleep -Seconds 4
    if (Test-AdminAuthenticatedShell -Dev $dev) {
      Write-Host 'OK admin QA session bootstrap'
      Test-AdminDropshipViaQaRoute -Dev $dev -Token $session.Token -DeviceId $session.DeviceId
    } else {
      Write-Host 'WARN admin QA session bootstrap (publish admin APK with QA channel to enable signed-in device probe)'
      $dump = Get-AdbUiDumpXml -Dev $dev
      $bits = [regex]::Matches($dump, '(?:text|content-desc)="([^"]{2,60})"') |
        ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $_.Trim() } |
        Select-Object -Unique |
        Select-Object -First 20
      if ($bits) { Write-Host ("UI sample: " + ($bits -join ' | ')) }
    }
  } catch {
    Write-Host "WARN QA session bootstrap skipped: $($_.Exception.Message)"
    Write-Host 'API smoke still covers authenticated ops; publish a fresh admin APK for device session probe.'
  }
}

Write-Host 'Done. Finish manual feel-check for dropship, sellers, monetization, and orders.'
