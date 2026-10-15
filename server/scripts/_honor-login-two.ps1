param([string]$Serial = 'adb-AUWE025B11007019-pmcMRt._adb-tls-connect._tcp')
$ErrorActionPreference = 'Continue'
$shot = 'D:\lanicenterproject\docs\qa-evidence\honor-lane-smoke'
New-Item -ItemType Directory -Force -Path $shot | Out-Null

function DumpXml($Dev) {
  adb -s $Dev shell uiautomator dump /sdcard/lani-ui.xml 2>&1 | Out-Null
  return ((adb -s $Dev shell cat /sdcard/lani-ui.xml 2>$null) | Out-String)
}
function TapAllow($Dev) {
  for ($i=0;$i -lt 6;$i++) {
    $xml = DumpXml $Dev
    if ($xml -match 'permissioncontroller|Allow .+ notifications') {
      adb -s $Dev shell input tap 628 2303 2>&1 | Out-Null
      Start-Sleep 1
    } else { break }
  }
}
function TapEdit($Dev, $Index) {
  $xml = DumpXml $Dev
  $ms = [regex]::Matches($xml, 'class="android.widget.EditText"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
  if ($ms.Count -le $Index) { return $false }
  $m = $ms[$Index]
  $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value)/2)
  $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value)/2)
  adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
  return $true
}
function TypeText($Dev, $Text) {
  $t = $Text.Replace(' ', '%s')
  adb -s $Dev shell "input text '$t'" 2>&1 | Out-Null
}
function LoginApp($Dev, $Pkg, $Act, $Email, $Password, $ShotName) {
  Write-Host "Login $Pkg ..."
  adb -s $Dev shell am force-stop $Pkg 2>&1 | Out-Null
  adb -s $Dev shell pm clear $Pkg 2>&1 | Out-Null
  Start-Sleep 1
  adb -s $Dev shell am start -n $Act 2>&1 | Out-Null
  Start-Sleep 4
  TapAllow $Dev
  Start-Sleep 2
  # English chip if present
  $xml = DumpXml $Dev
  $em = [regex]::Match($xml, 'content-desc="English"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"|text="English"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
  if ($em.Success) {
    $g = if ($em.Groups[1].Value) {1} else {5}
    $x = [int](([int]$em.Groups[$g].Value + [int]$em.Groups[$g+2].Value)/2)
    $y = [int](([int]$em.Groups[$g+1].Value + [int]$em.Groups[$g+3].Value)/2)
    adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
    Start-Sleep 2
  }
  if (-not (TapEdit $Dev 0)) { Write-Host "FAIL no email field"; return }
  Start-Sleep 1
  for ($c=0;$c -lt 50;$c++) { adb -s $Dev shell input keyevent 67 2>&1 | Out-Null }
  TypeText $Dev $Email
  Start-Sleep 1
  TapEdit $Dev 1 | Out-Null
  Start-Sleep 1
  TypeText $Dev $Password
  Start-Sleep 1
  # Hide keyboard so Continue is visible
  adb -s $Dev shell input keyevent 4 2>&1 | Out-Null
  Start-Sleep 1
  $xml = DumpXml $Dev
  # Prefer the wide primary CTA near the bottom of the login card (not language chips).
  $best = $null
  $bestW = 0
  foreach ($m in [regex]::Matches($xml, 'clickable="true"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"|bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*clickable="true"')) {
    $x1 = [int]($(if ($m.Groups[1].Value) { $m.Groups[1].Value } else { $m.Groups[5].Value }))
    $y1 = [int]($(if ($m.Groups[2].Value) { $m.Groups[2].Value } else { $m.Groups[6].Value }))
    $x2 = [int]($(if ($m.Groups[3].Value) { $m.Groups[3].Value } else { $m.Groups[7].Value }))
    $y2 = [int]($(if ($m.Groups[4].Value) { $m.Groups[4].Value } else { $m.Groups[8].Value }))
    $w = $x2 - $x1
    if ($y1 -ge 1700 -and $y1 -le 2100 -and $w -gt $bestW) {
      $bestW = $w
      $best = @{ X = [int](($x1 + $x2) / 2); Y = [int](($y1 + $y2) / 2) }
    }
  }
  if ($best) {
    Write-Host ("Tap continue at {0},{1} w={2}" -f $best.X, $best.Y, $bestW)
    adb -s $Dev shell input tap $best.X $best.Y 2>&1 | Out-Null
  } else {
    Write-Host 'Tap continue fallback 628,1950'
    adb -s $Dev shell input tap 628 1950 2>&1 | Out-Null
  }
  Start-Sleep 12
  adb -s $Dev shell screencap -p /sdcard/$ShotName 2>&1 | Out-Null
  adb -s $Dev pull "/sdcard/$ShotName" "$shot\$ShotName" 2>&1 | Out-Null
  $xml = DumpXml $Dev
  if ($xml -match 'Invalid email|Invalid password|Invalid email/phone') {
    Write-Host "FAIL $Pkg still invalid credentials"
  } elseif ($xml -match 'Products|Orders|Dashboard|Suppliers|Buyers|Organizations|More') {
    Write-Host "PASS $Pkg authenticated"
  } else {
    Write-Host "WARN $Pkg ambiguous - see $ShotName"
  }
}

LoginApp $Serial 'com.lanicenter.supplier' 'com.lanicenter.supplier/.MainActivity' 'test-supplier@lanicenter.com' 'TestSupplier!2026' 'test-supplier.png'
LoginApp $Serial 'com.lanicenter.admin' 'com.lanicenter.admin/.MainActivity' 'test-admin@lanicenter.com' 'TestAdmin!2026' 'test-admin-orgs.png'
Write-Host DONE
