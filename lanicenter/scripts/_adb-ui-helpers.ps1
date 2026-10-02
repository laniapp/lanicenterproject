# Shared ADB UI helpers for Lani device smokes (Windows).
# Dot-source from app scripts: . (Join-Path ... '_adb-ui-helpers.ps1')

function Get-AdbUiDumpXml {
  param(
    [string]$Dev,
    [int]$TimeoutSec = 25
  )
  $dumpJob = Start-Job -ScriptBlock {
    param($d)
    adb -s $d shell uiautomator dump /sdcard/ui.xml 2>&1 | Out-Null
  } -ArgumentList $Dev
  if (-not (Wait-Job $dumpJob -Timeout $TimeoutSec)) {
    Stop-Job $dumpJob -ErrorAction SilentlyContinue
    Remove-Job $dumpJob -Force -ErrorAction SilentlyContinue
    return ''
  }
  Receive-Job $dumpJob -ErrorAction SilentlyContinue | Out-Null
  Remove-Job $dumpJob -Force -ErrorAction SilentlyContinue

  # Pull as a file so Kurdish/Arabic UTF-8 survives (adb shell cat mangles non-ASCII on Windows).
  $tmp = Join-Path $env:TEMP ('lani-ui-{0}.xml' -f [guid]::NewGuid().ToString('N'))
  $pullJob = Start-Job -ScriptBlock {
    param($d, $t)
    adb -s $d pull /sdcard/ui.xml $t 2>&1 | Out-Null
  } -ArgumentList $Dev, $tmp
  if (-not (Wait-Job $pullJob -Timeout $TimeoutSec)) {
    Stop-Job $pullJob -ErrorAction SilentlyContinue
    Remove-Job $pullJob -Force -ErrorAction SilentlyContinue
    return ''
  }
  Receive-Job $pullJob -ErrorAction SilentlyContinue | Out-Null
  Remove-Job $pullJob -Force -ErrorAction SilentlyContinue
  if (-not (Test-Path $tmp)) { return '' }
  try {
    return [System.IO.File]::ReadAllText($tmp, [System.Text.UTF8Encoding]::new($false))
  } finally {
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
  }
}

function Invoke-AdbTapBounds {
  param(
    [string]$Dev,
    [int]$X1,
    [int]$Y1,
    [int]$X2,
    [int]$Y2
  )
  $x = [int](($X1 + $X2) / 2)
  $y = [int](($Y1 + $Y2) / 2)
  adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
}

function Invoke-TapButtonText {
  param([string]$Dev, [string]$Label)
  $xml = Get-AdbUiDumpXml -Dev $Dev
  foreach ($m in [regex]::Matches($xml, 'text="' + [regex]::Escape($Label) + '"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    Invoke-AdbTapBounds -Dev $Dev -X1 $m.Groups[1].Value -Y1 $m.Groups[2].Value -X2 $m.Groups[3].Value -Y2 $m.Groups[4].Value
    return $true
  }
  return $false
}

function Invoke-TapContentDesc {
  param([string]$Dev, [string]$Pattern)
  $xml = Get-AdbUiDumpXml -Dev $Dev
  foreach ($m in [regex]::Matches($xml, 'content-desc="' + $Pattern + '"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    Invoke-AdbTapBounds -Dev $Dev -X1 $m.Groups[1].Value -Y1 $m.Groups[2].Value -X2 $m.Groups[3].Value -Y2 $m.Groups[4].Value
    return $true
  }
  return $false
}

function Invoke-TapContentDescPartial {
  param(
    [string]$Dev,
    [string]$Fragment,
    [int]$MinY = 0
  )
  $xml = Get-AdbUiDumpXml -Dev $Dev
  $escaped = [regex]::Escape($Fragment)
  $hits = New-Object System.Collections.Generic.List[object]
  foreach ($m in [regex]::Matches($xml, 'content-desc="([^"]*' + $escaped + '[^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    $y1 = [int]$m.Groups[3].Value
    if ($y1 -lt $MinY) { continue }
    $hits.Add($m) | Out-Null
  }
  if ($hits.Count -eq 0) { return $false }
  $pick = $hits | Sort-Object { [int]$_.Groups[3].Value } -Descending | Select-Object -First 1
  Invoke-AdbTapBounds -Dev $Dev -X1 $pick.Groups[2].Value -Y1 $pick.Groups[3].Value -X2 $pick.Groups[4].Value -Y2 $pick.Groups[5].Value
  return $true
}

function Invoke-TapBottomNavLabel {
  param(
    [string]$Dev,
    [string[]]$Fragments
  )
  foreach ($frag in $Fragments) {
    if (Invoke-TapContentDescPartial -Dev $Dev -Fragment $frag -MinY 1900) {
      return $true
    }
    if (Invoke-TapContentDescPartial -Dev $Dev -Fragment $frag) {
      return $true
    }
  }
  return $false
}

function Invoke-DismissPermissionDialogs {
  param(
    [string]$Dev,
    [int]$Attempts = 8
  )
  for ($i = 0; $i -lt $Attempts; $i++) {
    $xml = Get-AdbUiDumpXml -Dev $Dev
    if ($xml -match 'package="com\.google\.android\.permissioncontroller"' -or $xml -match 'text="Allow"') {
      if (Invoke-TapButtonText -Dev $Dev -Label 'Allow') {
        Start-Sleep -Seconds 2
        continue
      }
    }
    if ($xml -match 'text="While using the app"') {
      if (Invoke-TapButtonText -Dev $Dev -Label 'While using the app') {
        Start-Sleep -Seconds 2
        continue
      }
    }
    return
  }
}

function Grant-EmulatorRuntimePerms {
  param(
    [string]$Dev,
    [string]$PackageId,
    [string[]]$Permissions = @(
      'android.permission.POST_NOTIFICATIONS',
      'android.permission.ACCESS_FINE_LOCATION',
      'android.permission.ACCESS_COARSE_LOCATION',
      'android.permission.CAMERA',
      'android.permission.RECORD_AUDIO',
      'android.permission.READ_MEDIA_IMAGES',
      'android.permission.READ_MEDIA_VIDEO'
    )
  )
  if ($Dev -notmatch '^emulator-') { return }
  foreach ($perm in $Permissions) {
    adb -s $Dev shell pm grant $PackageId $perm 2>&1 | Out-Null
  }
}

function Test-UiMatchesAny {
  param(
    [string]$Xml,
    [string[]]$Patterns
  )
  foreach ($p in $Patterns) {
    if ($Xml -match $p) { return $true }
  }
  return $false
}

function Wait-UiMatchesAny {
  param(
    [string]$Dev,
    [string[]]$Patterns,
    [int]$TimeoutSec = 25
  )
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    Invoke-DismissPermissionDialogs -Dev $Dev | Out-Null
    $xml = Get-AdbUiDumpXml -Dev $Dev
    if (Test-UiMatchesAny -Xml $xml -Patterns $Patterns) { return $xml }
    Start-Sleep -Seconds 2
  }
  return $null
}

function Invoke-TapBottomNavIndex {
  param(
    [string]$Dev,
    [int]$Index,
    [int]$MinY = 1900
  )
  $xml = Get-AdbUiDumpXml -Dev $Dev
  $hits = New-Object System.Collections.Generic.List[object]
  foreach ($m in [regex]::Matches($xml, 'class="android.widget.Button"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
    $y1 = [int]$m.Groups[2].Value
    if ($y1 -lt $MinY) { continue }
    $hits.Add($m) | Out-Null
  }
  if ($hits.Count -eq 0) {
    foreach ($m in [regex]::Matches($xml, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*(?:clickable="true"|focusable="true")')) {
      $y1 = [int]$m.Groups[2].Value
      if ($y1 -lt $MinY) { continue }
      $hits.Add($m) | Out-Null
    }
  }
  if ($hits.Count -eq 0) {
    foreach ($m in [regex]::Matches($xml, '(?:clickable="true"|focusable="true")[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
      $y1 = [int]$m.Groups[2].Value
      if ($y1 -lt $MinY) { continue }
      $hits.Add($m) | Out-Null
    }
  }
  $sorted = @($hits | Sort-Object { [int]$_.Groups[1].Value })
  if ($sorted.Count -le $Index) { return $false }
  $pick = $sorted[$Index]
  Invoke-AdbTapBounds -Dev $Dev -X1 $pick.Groups[1].Value -Y1 $pick.Groups[2].Value -X2 $pick.Groups[3].Value -Y2 $pick.Groups[4].Value
  return $true
}

