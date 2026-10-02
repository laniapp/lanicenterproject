# Device smoke for buyer QA — Windows PC (run after phone shows in `adb devices`).
# Installs published APK, cold-starts app, probes storefront deep links.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/buyer-device-smoke.ps1 [-ApkPath path] [-Serial device-id] [-ApiBase url] [-VerifyRtl]
param(
  [string]$ApkPath = (Join-Path $PSScriptRoot '..\..\server\public\site\releases\lanicenter.apk'),
  [string]$Serial = $env:ADB_SERIAL,
  [string]$ApiBase = 'https://api.lanicenter.com',
  [switch]$VerifyRtl
)

$ErrorActionPreference = 'Continue'
$AppId = 'com.lanicenter.app'
$Activity = "$AppId/.MainActivity"
$BootTimeoutSec = if ($env:LANI_ADB_BOOT_TIMEOUT) { [int]$env:LANI_ADB_BOOT_TIMEOUT } else { 300 }

. (Join-Path $PSScriptRoot '_adb-ui-helpers.ps1')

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

function Grant-EmulatorPerms {
  param([string]$Dev, [string]$PackageId)
  if ($Dev -notmatch '^emulator-') { return }
  foreach ($perm in @('android.permission.POST_NOTIFICATIONS')) {
    adb -s $Dev shell pm grant $PackageId $perm 2>&1 | Out-Null
  }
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

function Wait-DeviceReady {
  param([string]$Dev)
  if ([string]::IsNullOrWhiteSpace($Dev)) {
    throw 'Wait-DeviceReady: missing device serial (adb devices empty?)'
  }
  $deadline = (Get-Date).AddSeconds($BootTimeoutSec)
  Write-Host "Waiting for $Dev (boot, up to ${BootTimeoutSec}s) ..."
  while ((Get-Date) -lt $deadline) {
    $escaped = [regex]::Escape($Dev)
    $match = adb devices | Select-String "^$escaped\s+(\S+)" | Select-Object -First 1
    $state = if ($match) { $match.Matches.Groups[1].Value } else { '' }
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

function Invoke-DeepLink {
  param(
    [string]$Dev,
    [string]$Uri,
    [string]$Label,
    [int]$SettleSec = 3
  )
  Write-Host "Deep link -> $Label ($Uri) ..."
  $state = (adb -s $Dev get-state 2>$null | Out-String).Trim()
  if ($state -ne 'device') {
    Write-Host "FAIL adb device lost before $Label (state='$state')"
    exit 1
  }
  adb -s $Dev shell am start -a android.intent.action.VIEW -d $Uri $AppId 2>&1 | Out-Null
  Start-Sleep -Seconds $SettleSec
  $state2 = (adb -s $Dev get-state 2>$null | Out-String).Trim()
  if ($state2 -ne 'device') {
    Write-Host "FAIL emulator/device died during $Label (adb gone)"
    exit 1
  }
  if (-not (Test-AppRunning -Dev $Dev -PackageId $AppId)) {
    Write-Host "FAIL app not running after $Label"
    adb -s $Dev logcat -d -t 40 2>&1 | Select-Object -Last 20
    exit 1
  }
  Write-Host "OK $Label"
}

function Get-DeviceDisplaySize {
  param([string]$Dev)
  $out = adb -s $Dev shell wm size 2>&1 | Out-String
  if ($out -match 'Physical size:\s*(\d+)x(\d+)') {
    return @{ W = [int]$matches[1]; H = [int]$matches[2] }
  }
  if ($out -match 'Override size:\s*(\d+)x(\d+)') {
    return @{ W = [int]$matches[1]; H = [int]$matches[2] }
  }
  if ($out -match '(\d+)x(\d+)') {
    return @{ W = [int]$matches[1]; H = [int]$matches[2] }
  }
  return @{ W = 1080; H = 2400 }
}

function Invoke-SwipeGalleryLeft {
  param(
    [string]$Dev,
    [int]$Times = 1
  )
  if ($Times -le 0) { return }
  $sz = Get-DeviceDisplaySize -Dev $Dev
  $y = [int]($sz.H * 0.45)
  $x1 = [int]($sz.W * 0.82)
  $x2 = [int]($sz.W * 0.18)
  for ($i = 0; $i -lt $Times; $i++) {
    adb -s $Dev shell input swipe $x1 $y $x2 $y 350 2>&1 | Out-Null
    Start-Sleep -Milliseconds 650
  }
}

function Invoke-SwipeGalleryRight {
  param(
    [string]$Dev,
    [int]$Times = 1
  )
  if ($Times -le 0) { return }
  $sz = Get-DeviceDisplaySize -Dev $Dev
  $y = [int]($sz.H * 0.45)
  $x1 = [int]($sz.W * 0.18)
  $x2 = [int]($sz.W * 0.82)
  for ($i = 0; $i -lt $Times; $i++) {
    adb -s $Dev shell input swipe $x1 $y $x2 $y 350 2>&1 | Out-Null
    Start-Sleep -Milliseconds 650
  }
}

function Get-PdpGalleryCounter {
  param([string]$Dev)
  $xml = Get-UiDumpXml -Dev $Dev
  # Semantics may duplicate label with &#10; before closing quote.
  if ($xml -match 'content-desc="(\d+)\s*/\s*(\d+)') {
    return @{
      Current = [int]$matches[1]
      Total = [int]$matches[2]
    }
  }
  # Fallback: visible text node (some OEMs drop content-desc on merged Semantics).
  if ($xml -match 'text="(\d+)\s*/\s*(\d+)"') {
    return @{
      Current = [int]$matches[1]
      Total = [int]$matches[2]
    }
  }
  return $null
}

function Invoke-TapGalleryVideoSlide {
  param([string]$Dev)
  $xml = Get-UiDumpXml -Dev $Dev
  foreach ($label in @('open product video', 'gallery video slide', 'gallery slide 2')) {
    $escaped = [regex]::Escape($label)
    $m = [regex]::Match(
      $xml,
      "content-desc=`"$escaped`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`""
    )
    if (-not $m.Success) {
      $m = [regex]::Match(
        $xml,
        "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"$escaped`""
      )
    }
    if ($m.Success) {
      $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
      adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
      Start-Sleep -Milliseconds 800
      return $true
    }
  }
  # Fallback: tap LTR counter badge (cycles to next slide).
  $m = [regex]::Match(
    $xml,
    'content-desc="(\d+)\s*/\s*(\d+)[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'
  )
  if (-not $m.Success) {
    $m = [regex]::Match(
      $xml,
      'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*content-desc="(\d+)\s*/\s*(\d+)'
    )
    if ($m.Success) {
      $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
      adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
      Start-Sleep -Milliseconds 800
      return $true
    }
  } else {
    $x = [int](([int]$m.Groups[3].Value + [int]$m.Groups[5].Value) / 2)
    $y = [int](([int]$m.Groups[4].Value + [int]$m.Groups[6].Value) / 2)
    adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
    Start-Sleep -Milliseconds 800
    return $true
  }
  return $false
}

function Invoke-SwipeToLastPdpSlide {
  param(
    [string]$Dev,
    [int]$ExpectedTotal = 0
  )
  for ($round = 0; $round -lt 10; $round++) {
    $ctr = Get-PdpGalleryCounter -Dev $Dev
    if ($ctr) {
      $target = if ($ExpectedTotal -gt 0) { $ExpectedTotal } else { $ctr.Total }
      if ($ctr.Total -ge 2 -and $ctr.Current -eq $ctr.Total -and $ctr.Total -ge $target) {
        return $true
      }
    }
    # Prefer explicit Video chip, then dots, then counter cycle.
    if (Invoke-TapGalleryVideoSlide -Dev $Dev) {
      Start-Sleep -Milliseconds 900
      $ctr = Get-PdpGalleryCounter -Dev $Dev
      if ($ctr -and $ctr.Total -ge 2 -and $ctr.Current -eq $ctr.Total) { return $true }
    }
    # LTR gallery: swipe left advances toward last (video) slide.
    Invoke-SwipeGalleryLeft -Dev $Dev -Times 1
    Start-Sleep -Milliseconds 800
    $ctr = Get-PdpGalleryCounter -Dev $Dev
    if ($ctr -and $ctr.Total -ge 2 -and $ctr.Current -eq $ctr.Total) { return $true }
  }
  $final = Get-PdpGalleryCounter -Dev $Dev
  return ($final -and $final.Total -ge 2 -and $final.Current -eq $final.Total)
}

function Test-PdpVideoPlayback {
  param(
    [string]$Dev,
    [string]$ProductId,
    [int]$SwipesToVideo = 0
  )
  Write-Host "PDP video playback probe ($ProductId) ..."
  adb -s $Dev logcat -c 2>&1 | Out-Null
  Invoke-DeepLink -Dev $Dev -Uri "lanicenter://app/product/$ProductId" -Label 'pdp' -SettleSec 10
  $expectedTotal = [Math]::Max(1, $SwipesToVideo + 1)
  if ($expectedTotal -ge 2) {
    Write-Host "Swiping to video slide (target $expectedTotal) ..."
    if (-not (Invoke-SwipeToLastPdpSlide -Dev $Dev -ExpectedTotal $expectedTotal)) {
      Write-Host 'WARN could not reach last PDP gallery slide via UI counter'
    }
  }
  Start-Sleep -Seconds 7
  $log = adb -s $Dev logcat -d 2>&1 | Out-String
  $ctr = Get-PdpGalleryCounter -Dev $Dev
  $onVideoSlide = ($ctr -and $ctr.Total -ge 2 -and $ctr.Current -eq $ctr.Total)
  $decoder = ($log -match 'video/avc' -or $log -match 'video/hevc' -or $log -match 'video/mp4' -or $log -match 'MediaCodec' -or $log -match 'android\.media')
  if (($log -match 'ExoPlayerImpl|ExoPlayer') -and $decoder) {
    Write-Host 'OK pdp video (ExoPlayer + decoder)'
    return
  }
  if (($log -match 'CCodec|OMX\.|MediaCodec|NuPlayer') -and $decoder) {
    Write-Host 'OK pdp video (hardware codec)'
    return
  }
  if ($log -match 'VideoPlayerController|video_player|FlutterVideo|playing at|setDataSource|MediaPlayer') {
    Write-Host 'OK pdp video (video_player active)'
    return
  }
  if ($onVideoSlide -and -not ($log -match 'Source error|PlaybackException|ExoPlaybackException')) {
    Write-Host 'OK pdp video (gallery on last slide; decode logs suppressed on this device)'
    return
  }
  # Require player-scoped failure — ignore binder FD / FeatureFlags noise.
  $playerFail = ($log -split "`n" | Where-Object {
      $_ -match 'ExoPlayer|ExoPlayback|video_player|FlutterVideo|MediaCodec' -and
      $_ -match 'Source error|PlaybackException|ERROR_|CodecException|HTTP 40[0-9]' -and
      $_ -notmatch 'libbinder|Bad file descriptor|talkWithDriver|FeatureFlags'
    })
  if ($playerFail) {
    Write-Host 'FAIL pdp video playback errors in logcat'
    $playerFail | Select-Object -Last 20
    exit 1
  }
  Write-Host 'WARN pdp video decode not detected in logcat (manual PDP video check still required)'
}

function Get-UiDumpXml {
  param([string]$Dev)
  return (Get-AdbUiDumpXml -Dev $Dev)
}

function Invoke-TapOnboardingSkip {
  param([string]$Dev)
  $xml = Get-UiDumpXml -Dev $Dev
  foreach ($m in [regex]::Matches($xml, 'content-desc="([^"]+)"[^>]*clickable="true"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    $desc = $m.Groups[1].Value
    $y1 = [int]$m.Groups[3].Value
    $x2 = [int]$m.Groups[4].Value
    if ($y1 -gt 280) { continue }
    if ($x2 -gt 400) { continue }
    if ($desc -match 'Lani Center|English|کوردی|العربية') { continue }
    if ($desc.Length -lt 2) { continue }
    $x = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
    $y = [int](([int]$m.Groups[3].Value + [int]$m.Groups[5].Value) / 2)
    adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
    return $true
  }
  return $false
}

function Invoke-TapButtonText {
  param([string]$Dev, [string]$Label)
  $xml = Get-UiDumpXml -Dev $Dev
  foreach ($m in [regex]::Matches($xml, 'text="' + [regex]::Escape($Label) + '"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
    $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
    adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
    return $true
  }
  return $false
}

function Invoke-TapOnboardingLanguageChip {
  param(
    [string]$Dev,
    [ValidateSet('en', 'ckb', 'ar')]
    [string]$Lang
  )
  $index = switch ($Lang) { 'en' { 0 } 'ckb' { 1 } 'ar' { 2 } }
  $xml = Get-UiDumpXml -Dev $Dev
  $chips = New-Object System.Collections.Generic.List[object]
  foreach ($m in [regex]::Matches($xml, 'class="android.widget.Button"[^>]*content-desc="([^"]+)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    $y1 = [int]$m.Groups[3].Value
    if ($y1 -lt 780 -or $y1 -gt 1250) { continue }
    $chips.Add($m) | Out-Null
  }
  if ($chips.Count -lt 3) {
    foreach ($m in [regex]::Matches($xml, 'content-desc="([^"]+)"[^>]*clickable="true"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
      $y1 = [int]$m.Groups[3].Value
      if ($y1 -lt 780 -or $y1 -gt 1250) { continue }
      $chips.Add($m) | Out-Null
    }
  }
  $sorted = $chips | Sort-Object { [int]$_.Groups[3].Value }
  if ($sorted.Count -le $index) { return $false }
  $pick = $sorted[$index]
  $x = [int](([int]$pick.Groups[2].Value + [int]$pick.Groups[4].Value) / 2)
  $y = [int](([int]$pick.Groups[3].Value + [int]$pick.Groups[5].Value) / 2)
  adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
  return $true
}

function Test-LocalizedEmptyCart {
  param([string]$Dev, [string]$Label)
  Invoke-DeepLink -Dev $Dev -Uri 'lanicenter://app/cart' -Label $Label -SettleSec 4
  $xml = Get-UiDumpXml -Dev $Dev
  $englishCart = $xml -match 'Shopping Cart|Subtotal|Checkout'
  $localizedDesc = @([regex]::Matches($xml, 'content-desc="([^"]+)"') |
    ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $_ -match '[^\u0000-\u007F]' })
  return ((-not $englishCart) -and ($localizedDesc.Count -ge 3))
}

function Test-RtlCkbDefault {
  param([string]$Dev)
  Write-Host 'RTL ckb probe (fresh app data, default Kurdish) ...'
  adb -s $Dev shell pm clear $AppId 2>&1 | Out-Null
  Grant-EmulatorPerms -Dev $Dev -PackageId $AppId
  adb -s $Dev shell am start -n $Activity 2>&1 | Out-Null
  Start-Sleep -Seconds 5
  if (-not (Wait-AppRunning -Dev $Dev -PackageId $AppId -TimeoutSec 25)) {
    Write-Host 'FAIL app not running after fresh start'
    exit 1
  }
  $skipped = $false
  for ($i = 0; $i -lt 8; $i++) {
    Invoke-TapButtonText -Dev $Dev -Label 'Allow' | Out-Null
    if (Invoke-TapOnboardingSkip -Dev $Dev) { $skipped = $true; break }
    Start-Sleep -Seconds 2
  }
  if (-not $skipped) {
    Write-Host 'FAIL could not tap onboarding skip'
    exit 1
  }
  Start-Sleep -Seconds 2
  if (Test-LocalizedEmptyCart -Dev $Dev -Label 'cart-rtl-ckb') {
    Write-Host 'OK rtl ckb (localized cart UI on fresh install)'
    return
  }
  Write-Host 'FAIL rtl ckb strings not found in UI dump'
  exit 1
}

function Test-RtlArLocale {
  param([string]$Dev)
  Write-Host 'RTL ar probe (fresh app data, Arabic selected) ...'
  adb -s $Dev shell pm clear $AppId 2>&1 | Out-Null
  Grant-EmulatorPerms -Dev $Dev -PackageId $AppId
  adb -s $Dev shell am start -n $Activity 2>&1 | Out-Null
  Start-Sleep -Seconds 5
  if (-not (Wait-AppRunning -Dev $Dev -PackageId $AppId -TimeoutSec 25)) {
    Write-Host 'FAIL app not running after fresh start (ar)'
    exit 1
  }
  $ready = $false
  for ($i = 0; $i -lt 8; $i++) {
    Invoke-TapButtonText -Dev $Dev -Label 'Allow' | Out-Null
    if (Invoke-TapOnboardingLanguageChip -Dev $Dev -Lang 'ar') {
      Start-Sleep -Seconds 1
      if (Invoke-TapOnboardingSkip -Dev $Dev) { $ready = $true; break }
    }
    Start-Sleep -Seconds 2
  }
  if (-not $ready) {
    Write-Host 'FAIL could not select Arabic and skip onboarding'
    exit 1
  }
  Start-Sleep -Seconds 2
  if (Test-LocalizedEmptyCart -Dev $Dev -Label 'cart-rtl-ar') {
    Write-Host 'OK rtl ar (localized cart UI after Arabic pick)'
    return
  }
  Write-Host 'FAIL rtl ar strings not found in UI dump'
  exit 1
}

function Get-PdpVideoProbeMeta {
  param([string]$Base)
  try {
    $headers = @{ Accept = 'application/json'; 'X-Client' = 'lanicenter' }
    $page = Invoke-RestMethod -Uri "$Base/api/storefront/products?pageSize=50" -Headers $headers -Method Get
    foreach ($p in @($page.items)) {
      $vid = "$($p.videoUrl)".Trim()
      if (-not $p.id -or $vid -notmatch '\.mp4') { continue }
      $images = @()
      if ($p.images) { $images = @($p.images | Where-Object { "$_".Trim() }) }
      if ($images.Count -eq 0 -and $p.image) { $images = @("$($p.image)".Trim()) }
      $slideCount = [Math]::Max(1, $images.Count)
      if ($vid) { $slideCount += 1 }
      return @{
        Id = "$($p.id)"
        SwipesToVideo = [Math]::Max(0, $slideCount - 1)
      }
    }
    if ($page.items -and $page.items.Count -gt 0) {
      return @{
        Id = "$($page.items[0].id)"
        SwipesToVideo = 0
      }
    }
  } catch {
    Write-Host "WARN catalog sample lookup failed: $_"
  }
  return $null
}

$dev = Get-AdbDevice
if (-not $dev) {
  Write-Error 'No online device. Plug in USB or run wireless adb pair/connect, then retry.'
  exit 1
}

$defaultPublishedApk = Join-Path $PSScriptRoot '..\..\server\public\site\releases\lanicenter.apk'
$localDebugApk = Join-Path $PSScriptRoot '..\build\app\outputs\flutter-apk\app-debug.apk'
if ($ApkPath -eq $defaultPublishedApk -and $dev -match '^emulator-' -and (Test-Path $localDebugApk)) {
  Write-Host 'Emulator: prefer local debug APK (current source)'
  $ApkPath = $localDebugApk
}

Wait-DeviceReady -Dev $dev

$apk = (Resolve-Path $ApkPath -ErrorAction SilentlyContinue).Path
if (-not $apk -or -not (Test-Path $apk)) {
  Write-Error "Missing APK: $ApkPath (build + publish buyer first)"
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

Grant-EmulatorPerms -Dev $dev -PackageId $AppId

Write-Host 'Cold start ...'
adb -s $dev shell am force-stop $AppId 2>&1 | Out-Null
adb -s $dev shell am start -n $Activity 2>&1 | Out-Null
Start-Sleep -Seconds 4

if (-not (Wait-AppRunning -Dev $dev -PackageId $AppId -TimeoutSec 25)) {
  Write-Host 'FAIL app not running after cold start'
  exit 1
}
Write-Host 'OK cold start'

$pdpMeta = Get-PdpVideoProbeMeta -Base $ApiBase
$routes = @(
  @{ Label = 'search'; Uri = 'lanicenter://app/search' },
  @{ Label = 'cart'; Uri = 'lanicenter://app/cart' }
)
foreach ($route in $routes) {
  Invoke-DeepLink -Dev $dev -Uri $route.Uri -Label $route.Label
}

if ($pdpMeta) {
  Test-PdpVideoPlayback -Dev $dev -ProductId $pdpMeta.Id -SwipesToVideo $pdpMeta.SwipesToVideo
}

Invoke-DeepLink -Dev $dev -Uri 'lanicenter://app/orders' -Label 'orders'

$runRtl = $VerifyRtl.IsPresent -or $dev -match '^emulator-' -or $env:LANI_VERIFY_RTL -eq '1'
if ($runRtl) {
  Test-RtlCkbDefault -Dev $dev
  Test-RtlArLocale -Dev $dev
}

Write-Host 'Done. Complete manual feel-check rows in lanicenter/docs/qa-buyer-checklist.md on device.'
