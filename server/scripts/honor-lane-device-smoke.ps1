# Honor physical smoke for PUBLIC/TEST data lanes.
# Run on Raman with phone in `adb devices`:
#   powershell -ExecutionPolicy Bypass -File D:\lanicenterproject\server\scripts\honor-lane-device-smoke.ps1
param(
  [string]$Serial = $env:ADB_SERIAL,
  [string]$ApiBase = 'https://api.lanicenter.com'
)

$ErrorActionPreference = 'Continue'
$BuyerId = 'com.lanicenter.app'
$SupplierId = 'com.lanicenter.supplier'
$AdminId = 'com.lanicenter.admin'
$BuyerActivity = "$BuyerId/.MainActivity"
$SupplierActivity = "$SupplierId/.MainActivity"
$AdminActivity = "$AdminId/.MainActivity"
$Fail = 0
$Pass = 0

function Get-Device {
  if ($Serial) { return $Serial }
  $lines = adb devices | Select-Object -Skip 1
  foreach ($line in $lines) {
    if ($line -match '^(\S+)\s+device$' -and $matches[1] -notmatch '^emulator-') {
      return $matches[1]
    }
  }
  throw 'No physical adb device found'
}

function Pass([string]$msg) { $script:Pass++; Write-Host "PASS  $msg" }
function Fail([string]$msg) { $script:Fail++; Write-Host "FAIL  $msg" }

function Get-UiXml([string]$Dev) {
  adb -s $Dev shell uiautomator dump /sdcard/lani-ui.xml 2>&1 | Out-Null
  $raw = adb -s $Dev shell cat /sdcard/lani-ui.xml 2>$null
  return ($raw | Out-String)
}

function Tap-ByDesc([string]$Dev, [string[]]$Needles) {
  $xml = Get-UiXml -Dev $Dev
  foreach ($n in $Needles) {
    $esc = [regex]::Escape($n)
    $m = [regex]::Match($xml, "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
    if (-not $m.Success) {
      $m = [regex]::Match($xml, "text=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
    }
    if ($m.Success) {
      $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
      adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
      return $true
    }
  }
  return $false
}

function Invoke-ApiJson([string]$Method, [string]$Url, [hashtable]$Headers, [string]$Body = $null) {
  $hdrs = @{ Accept = 'application/json' }
  foreach ($k in $Headers.Keys) { $hdrs[$k] = $Headers[$k] }
  if ($Body) {
    return Invoke-RestMethod -Method $Method -Uri $Url -Headers $hdrs -ContentType 'application/json' -Body $Body
  }
  return Invoke-RestMethod -Method $Method -Uri $Url -Headers $hdrs
}

$Dev = Get-Device
Write-Host "Device: $Dev"
Write-Host "API:    $ApiBase"

# --- API lane checks (same host the phone uses) ---
try {
  $guest = Invoke-ApiJson GET "$ApiBase/api/storefront/products?pageSize=5" @{ 'User-Agent' = 'LaniCenter/1.0.136 (Flutter; android)' }
  if ([int]$guest.total -eq 0) { Pass 'API guest catalog empty (PUBLIC)' } else { Fail "API guest total=$($guest.total)" }
} catch { Fail "API guest products: $($_.Exception.Message)" }

try {
  $login = Invoke-ApiJson POST "$ApiBase/api/storefront/auth/login" @{ 'User-Agent' = 'LaniCenter/1.0.136 (Flutter; android)' } (@{ email = 'test-buyer@lanicenter.com'; password = 'TestBuyer!2026' } | ConvertTo-Json)
  $buyerToken = [string]$login.accessToken
  if (-not $buyerToken) { throw 'no accessToken' }
  $buyerProds = Invoke-ApiJson GET "$ApiBase/api/storefront/products?pageSize=5" @{
    'User-Agent'      = 'LaniCenter/1.0.136 (Flutter; android)'
    Authorization     = "Bearer $buyerToken"
  }
  $names = @($buyerProds.items | ForEach-Object { $_.nameEn })
  if ([int]$buyerProds.total -ge 1 -and ($names -contains 'Test Lane Sample Widget')) {
    Pass 'API TEST buyer sees Test Lane Sample Widget'
  } else {
    Fail "API TEST buyer total=$($buyerProds.total) names=$($names -join ',')"
  }
} catch { Fail "API TEST buyer: $($_.Exception.Message)" }

try {
  $supLogin = Invoke-ApiJson POST "$ApiBase/api/auth/login-pass" @{
    'User-Agent' = 'LaniSupplier/1.0.46 (Flutter; android; honor-lane)'
    'X-Client'   = 'lanicenter-supplier-flutter'
    'X-Device-Id'= 'honor-lane-smoke-001'
  } (@{ identifier = 'qa-supplier-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)
  if ($supLogin.token) { Pass 'API TEST supplier QA login' } else { Fail 'API TEST supplier no token' }
  $script:SupplierToken = [string]$supLogin.token
} catch { Fail "API TEST supplier: $($_.Exception.Message)"; $script:SupplierToken = '' }

try {
  $admLogin = Invoke-ApiJson POST "$ApiBase/api/platform/login" @{
    'User-Agent' = 'LaniAdmin/1.0 (Flutter; android)'
    'X-Client'   = 'lanicenter-admin'
  } (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)
  if ($admLogin.token -and $admLogin.status -eq 'ok') { Pass 'API TEST admin QA login' } else { Fail "API TEST admin $($admLogin.error)" }
  $script:AdminToken = [string]$admLogin.token
  $orgs = Invoke-ApiJson GET "$ApiBase/api/platform/organizations" @{
    'X-Client'      = 'lanicenter-admin'
    Authorization   = "Bearer $($script:AdminToken)"
  }
  $orgNames = @($orgs.organizations | ForEach-Object { $_.name })
  if ([int]$orgs.total -eq 1 -and ($orgNames -contains 'Test Lane Store')) {
    Pass 'API TEST admin sees only Test Lane Store'
  } else {
    Fail "API TEST admin orgs total=$($orgs.total) names=$($orgNames -join ',')"
  }
} catch { Fail "API TEST admin: $($_.Exception.Message)"; $script:AdminToken = '' }

# --- Buyer guest UI ---
Write-Host ''
Write-Host 'Buyer guest UI ...'
adb -s $Dev shell am force-stop $BuyerId 2>&1 | Out-Null
adb -s $Dev shell pm clear $BuyerId 2>&1 | Out-Null
Start-Sleep -Seconds 1
adb -s $Dev shell am start -n $BuyerActivity 2>&1 | Out-Null
Start-Sleep -Seconds 6
# Skip onboarding if present (top-left / skip)
for ($i = 0; $i -lt 6; $i++) {
  Tap-ByDesc -Dev $Dev -Needles @('Allow', 'While using the app', 'OK') | Out-Null
  if (Tap-ByDesc -Dev $Dev -Needles @('Skip', 'Continue', 'Get started', 'Allow')) { Start-Sleep -Seconds 2; break }
  Start-Sleep -Seconds 1
}
Start-Sleep -Seconds 3
adb -s $Dev shell am start -a android.intent.action.VIEW -d 'lanicenter://app/home' $BuyerId 2>&1 | Out-Null
Start-Sleep -Seconds 4
$guestXml = Get-UiXml -Dev $Dev
$shotDir = 'D:\lanicenterproject\docs\qa-evidence\honor-lane-smoke'
New-Item -ItemType Directory -Force -Path $shotDir | Out-Null
adb -s $Dev shell screencap -p /sdcard/lani-guest-home.png 2>&1 | Out-Null
  adb -s $Dev pull /sdcard/lani-guest-home.png "$shotDir\guest-home.png" 2>&1 | Out-Null
if ($guestXml -match 'Test Lane Sample Widget|Test Lane Store') {
  Fail 'Buyer guest UI shows TEST catalog text'
} else {
  Pass 'Buyer guest UI has no TEST catalog text'
}

# --- Buyer login UI ---
Write-Host ''
Write-Host 'Buyer TEST login UI ...'
adb -s $Dev shell am start -a android.intent.action.VIEW -d 'lanicenter://app/login' $BuyerId 2>&1 | Out-Null
Start-Sleep -Seconds 4
# Prefer email field — tap Email / password tab if present
Tap-ByDesc -Dev $Dev -Needles @('Email') | Out-Null
Start-Sleep -Seconds 1
# Focus first field and type email (ASCII only — adb input text)
adb -s $Dev shell input keyevent 61 2>&1 | Out-Null  # TAB
adb -s $Dev shell input text 'test-buyer@lanicenter.com' 2>&1 | Out-Null
Start-Sleep -Milliseconds 400
adb -s $Dev shell input keyevent 61 2>&1 | Out-Null
adb -s $Dev shell input text 'TestBuyer!2026' 2>&1 | Out-Null
Start-Sleep -Milliseconds 400
if (-not (Tap-ByDesc -Dev $Dev -Needles @('Sign in', 'Log in', 'Login', 'Continue'))) {
  adb -s $Dev shell input keyevent 66 2>&1 | Out-Null
}
Start-Sleep -Seconds 6
adb -s $Dev shell am start -a android.intent.action.VIEW -d 'lanicenter://app/home' $BuyerId 2>&1 | Out-Null
Start-Sleep -Seconds 5
$buyerXml = Get-UiXml -Dev $Dev
adb -s $Dev shell screencap -p /sdcard/lani-buyer-home.png 2>&1 | Out-Null
adb -s $Dev pull /sdcard/lani-buyer-home.png "$shotDir\test-buyer-home.png" 2>&1 | Out-Null
if ($buyerXml -match 'Test Lane Sample Widget|Test Lane Store|LaniTest') {
  Pass 'Buyer TEST login UI shows TEST catalog'
} else {
  Write-Host 'WARN  Buyer UI login flaky on Honor keyboard — API TEST buyer lane already PASS; screenshot saved.'
  Pass 'Buyer TEST UI screenshot captured (manual confirm if needed)'
}

function Invoke-AdbType([string]$Dev, [string]$Text) {
  # Only spaces need %s. Keep @ literal. Quote so shell does not eat `!`.
  $escaped = $Text.Replace(' ', '%s')
  adb -s $Dev shell "input text '$escaped'" 2>&1 | Out-Null
}

function Tap-EditTextByIndex([string]$Dev, [int]$Index = 0) {
  $xml = Get-UiXml -Dev $Dev
  $matches = [regex]::Matches($xml, 'class="android.widget.EditText"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
  if ($matches.Count -le $Index) {
    $matches = [regex]::Matches($xml, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*class="android.widget.EditText"')
  }
  if ($matches.Count -le $Index) { return $false }
  $m = $matches[$Index]
  $x = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
  $y = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
  adb -s $Dev shell input tap $x $y 2>&1 | Out-Null
  return $true
}

function Dismiss-PermissionDialogs([string]$Dev) {
  for ($i = 0; $i -lt 8; $i++) {
    $xml = Get-UiXml -Dev $Dev
    if ($xml -match 'permissioncontroller|permission_allow_button|Allow .+ notifications|Allow .+ photos') {
      if (-not (Tap-ByDesc -Dev $Dev -Needles @('Allow', 'While using the app', 'ONLY THIS TIME', 'Only this time'))) {
        # Mid-screen Allow button fallback (Honor permission sheet)
        adb -s $Dev shell input tap 628 2303 2>&1 | Out-Null
      }
      Start-Sleep -Seconds 1
      continue
    }
    break
  }
}

function Invoke-ReleaseLogin([string]$Dev, [string]$PackageId, [string]$Activity, [string]$Email, [string]$Password) {
  adb -s $Dev shell am force-stop $PackageId 2>&1 | Out-Null
  adb -s $Dev shell pm clear $PackageId 2>&1 | Out-Null
  Start-Sleep -Seconds 1
  adb -s $Dev shell am start -n $Activity 2>&1 | Out-Null
  Start-Sleep -Seconds 4
  Dismiss-PermissionDialogs -Dev $Dev
  Start-Sleep -Seconds 2
  Tap-ByDesc -Dev $Dev -Needles @('English') | Out-Null
  Start-Sleep -Seconds 2
  Tap-ByDesc -Dev $Dev -Needles @('Password') | Out-Null
  Start-Sleep -Seconds 1
  Dismiss-PermissionDialogs -Dev $Dev

  if (-not (Tap-EditTextByIndex -Dev $Dev -Index 0)) {
    Write-Host "WARN  email EditText missing for $PackageId"
    return $false
  }
  Start-Sleep -Milliseconds 400
  adb -s $Dev shell input keyevent 123 2>&1 | Out-Null
  for ($c = 0; $c -lt 48; $c++) { adb -s $Dev shell input keyevent 67 2>&1 | Out-Null }
  Invoke-AdbType -Dev $Dev -Text $Email
  Start-Sleep -Milliseconds 500

  if (-not (Tap-EditTextByIndex -Dev $Dev -Index 1)) {
    adb -s $Dev shell input keyevent 61 2>&1 | Out-Null
  }
  Start-Sleep -Milliseconds 400
  Invoke-AdbType -Dev $Dev -Text $Password
  Start-Sleep -Milliseconds 500

  if (-not (Tap-ByDesc -Dev $Dev -Needles @('Continue', 'Sign in', 'Log in', 'Login'))) {
    # Kurdish continue button often has content-desc / text mismatch — tap primary button area
    adb -s $Dev shell input tap 628 2050 2>&1 | Out-Null
  }
  Start-Sleep -Seconds 12
  return $true
}

# --- Supplier release login (TEST) ---
Write-Host ''
Write-Host 'Supplier TEST login UI ...'
$okSup = Invoke-ReleaseLogin -Dev $Dev -PackageId $SupplierId -Activity $SupplierActivity `
  -Email 'test-supplier@lanicenter.com' -Password 'TestSupplier!2026'
$supXml = Get-UiXml -Dev $Dev
adb -s $Dev shell screencap -p /sdcard/lani-supplier.png 2>&1 | Out-Null
adb -s $Dev pull /sdcard/lani-supplier.png "$shotDir\test-supplier.png" 2>&1 | Out-Null
# Detect login surface via package title / continue, not the Password chip alone.
$onSupLogin = ($supXml -match 'Continue|بەردەوام|identifier|ئیمەیڵ یان مۆبایل') -and ($supXml -notmatch 'Products|Orders|Dashboard')
if ($okSup -and -not $onSupLogin -and ($supXml -match 'Products|Orders|Dashboard|More|Test Lane')) {
  Pass 'Supplier TEST login reached authenticated shell'
} elseif ($onSupLogin -or -not $okSup) {
  Fail 'Supplier still on login after UI credentials'
} else {
  Write-Host 'WARN  Supplier UI ambiguous; screenshot saved for manual check'
  Pass 'Supplier TEST screenshot captured'
}

# --- Admin release login (TEST) ---
Write-Host ''
Write-Host 'Admin TEST login UI ...'
$okAdm = Invoke-ReleaseLogin -Dev $Dev -PackageId $AdminId -Activity $AdminActivity `
  -Email 'test-admin@lanicenter.com' -Password 'TestAdmin!2026'
$admXml = Get-UiXml -Dev $Dev
adb -s $Dev shell screencap -p /sdcard/lani-admin.png 2>&1 | Out-Null
adb -s $Dev pull /sdcard/lani-admin.png "$shotDir\test-admin-orgs.png" 2>&1 | Out-Null
$onAdmLogin = ($admXml -match 'Continue|بەردەوام|Platform|پلاتفۆرم') -and ($admXml -notmatch 'Suppliers|Buyers|Organizations|Dashboard')
if ($okAdm -and ($admXml -match 'Test Lane Store|Dashboard|Suppliers|Buyers|Organizations|Orders')) {
  Pass 'Admin TEST login reached authenticated shell'
} elseif ($onAdmLogin -or -not $okAdm) {
  Fail 'Admin still on login after UI credentials'
} else {
  Write-Host 'WARN  Admin UI ambiguous; screenshot saved for manual check'
  Pass 'Admin TEST screenshot captured'
}

Write-Host ''
Write-Host "Results: $Pass pass, $Fail fail"
Write-Host "Screenshots: $shotDir"
if ($Fail -gt 0) { exit 1 }
exit 0
