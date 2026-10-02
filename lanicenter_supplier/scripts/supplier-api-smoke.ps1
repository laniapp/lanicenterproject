# Authenticated supplier API smoke — orders, products, notifications.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/supplier-api-smoke.ps1 [-ApiBase url]
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$Email = $env:SUPPLIER_EMAIL,
  [string]$Password = $env:SUPPLIER_PASSWORD
)

if (-not $Email) { $Email = 'qa-supplier-smoke@lanicenter.local' }
if (-not $Password) { $Password = 'QaSmoke99!' }

. (Join-Path $PSScriptRoot '..\..\lanicenter\scripts\_http-retry.ps1')

$flutterUa = 'LaniSupplier/1.0.20+21 (Flutter; android; qa-smoke)'
$deviceId = 'qa-smoke-device-001'
$headers = @{
  Accept         = 'application/json'
  'Content-Type' = 'application/json'
  'X-Client'     = 'lanicenter-supplier-flutter'
  'User-Agent'   = $flutterUa
  'X-Device-Id'  = $deviceId
}

$pass = 0
$fail = 0
function Pass([string]$Name) { Write-Host "OK $Name"; $script:pass++ }
function Fail([string]$Name, [string]$Detail = '') {
  Write-Host "FAIL $Name"
  if ($Detail) { Write-Host "  $Detail" }
  $script:fail++
}

Write-Host "Supplier API smoke -> $ApiBase ($Email)"

try {
  $loginBody = @{ identifier = $Email; password = $Password } | ConvertTo-Json
  $login = Invoke-RestWithRetry -Uri "$ApiBase/api/auth/login-pass" -Method Post -Headers $headers -Body $loginBody
  if ($login.requires2FA) { throw 'QA account requires 2FA — run server/scripts/_ensure-qa-seller-staff.mjs on Linux' }
  $token = $login.token
  if (-not $token) { throw 'no token in login response' }
  Pass 'login'
} catch {
  Fail 'login' $_.Exception.Message
  Write-Host 'Hint: ssh Linux and run node scripts/_ensure-qa-seller-staff.mjs in server/'
  exit 1
}

$auth = @{
  Accept        = 'application/json'
  Authorization = "Bearer $token"
  'X-Client'    = 'lanicenter-supplier-flutter'
  'User-Agent'  = $flutterUa
  'X-Device-Id' = $deviceId
}

foreach ($check in @(
    @{ Name = 'me'; Url = "$ApiBase/api/auth/me"; Expect = 'email' },
    @{ Name = 'dashboard'; Url = "$ApiBase/api/dashboard"; Expect = 'stats' },
    @{ Name = 'products'; Url = "$ApiBase/api/products?pageSize=5"; Expect = 'value' },
    @{ Name = 'orders'; Url = "$ApiBase/api/orders?pageSize=5"; Expect = 'items' },
    @{ Name = 'notifications'; Url = "$ApiBase/api/notifications"; Expect = 'items' },
    @{ Name = 'settings'; Url = "$ApiBase/api/settings"; Expect = 'value' }
  )) {
  try {
    $r = Invoke-RestWithRetry -Uri $check.Url -Headers $auth -Method Get
    $json = ($r | ConvertTo-Json -Compress -Depth 8)
    if ($json -match [regex]::Escape($check.Expect)) {
      Pass $check.Name
    } else {
      Fail $check.Name "missing $($check.Expect)"
    }
  } catch {
    Fail $check.Name $_.Exception.Message
  }
}

Write-Host "---"
Write-Host "Passed: $pass  Failed: $fail"
if ($fail -gt 0) { exit 1 }
