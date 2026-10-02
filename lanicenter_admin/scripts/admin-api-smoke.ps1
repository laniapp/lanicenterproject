# Authenticated admin (platform) API smoke — dashboard, dropship, orders.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/admin-api-smoke.ps1 [-ApiBase url]
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$Email = $env:ADMIN_EMAIL,
  [string]$Password = $env:ADMIN_PASSWORD
)

if (-not $Email) { $Email = 'qa-admin-smoke@lanicenter.local' }
if (-not $Password) { $Password = 'QaSmoke99!' }

. (Join-Path $PSScriptRoot '..\..\lanicenter\scripts\_http-retry.ps1')

$headers = @{
  Accept         = 'application/json'
  'Content-Type' = 'application/json'
  'X-Client'     = 'lanicenter-admin'
}

$pass = 0
$fail = 0
function Pass([string]$Name) { Write-Host "OK $Name"; $script:pass++ }
function Fail([string]$Name, [string]$Detail = '') {
  Write-Host "FAIL $Name"
  if ($Detail) { Write-Host "  $Detail" }
  $script:fail++
}

Write-Host "Admin API smoke -> $ApiBase ($Email)"

try {
  $loginBody = @{ email = $Email; password = $Password } | ConvertTo-Json
  $login = Invoke-RestWithRetry -Uri "$ApiBase/api/platform/login" -Method Post -Headers $headers -Body $loginBody
  if ($login.status -eq 'mfa_required') { throw 'QA account requires MFA — run server/scripts/_ensure-qa-platform-operator.mjs on Linux' }
  $token = $login.token
  if (-not $token) { throw 'no token in login response' }
  Pass 'login'
} catch {
  Fail 'login' $_.Exception.Message
  Write-Host 'Hint: ssh Linux and run node scripts/_ensure-qa-platform-operator.mjs in server/'
  exit 1
}

$auth = @{
  Accept        = 'application/json'
  Authorization = "Bearer $token"
  'X-Client'    = 'lanicenter-admin'
}

foreach ($check in @(
    @{ Name = 'me'; Url = "$ApiBase/api/platform/me"; Expect = 'email' },
    @{ Name = 'dashboard'; Url = "$ApiBase/api/platform/dashboard"; Expect = 'orders' },
    @{ Name = 'organizations'; Url = "$ApiBase/api/platform/organizations?pageSize=5"; Expect = 'organizations' },
    @{ Name = 'dropship'; Url = "$ApiBase/api/platform/dropship/products?pageSize=5"; Expect = 'products' },
    @{ Name = 'orders'; Url = "$ApiBase/api/platform/orders?pageSize=5"; Expect = 'items' },
    @{ Name = 'health-ops'; Url = "$ApiBase/api/platform/health-ops"; Expect = 'health' }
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
