# Authenticated checkout smoke: COD + QI + ZAIN against storefront API.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/buyer-checkout-smoke.ps1 [-ApiBase url]
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$Email = $env:BUYER_EMAIL,
  [string]$Password = $env:BUYER_PASSWORD
)

if (-not $Email) { $Email = 'qa-buyer-smoke@lanicenter.local' }
if (-not $Password) { $Password = 'QaSmoke99!' }

. (Join-Path $PSScriptRoot '_http-retry.ps1')

$headers = @{
  Accept       = 'application/json'
  'X-Client'   = 'lanicenter'
  'Content-Type' = 'application/json'
}

$pass = 0
$fail = 0
function Pass([string]$Name) { Write-Host "OK $Name"; $script:pass++ }
function Fail([string]$Name, [string]$Detail = '') {
  Write-Host "FAIL $Name"
  if ($Detail) { Write-Host "  $Detail" }
  $script:fail++
}

Write-Host "Buyer checkout smoke -> $ApiBase ($Email)"

try {
  $loginBody = @{ identifier = $Email; password = $Password } | ConvertTo-Json
  $login = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/auth/login" -Method Post -Headers $headers -Body $loginBody
  $token = $login.accessToken
  if (-not $token) { $token = $login.token }
  if (-not $token) { throw 'no token in login response' }
  Pass 'login'
} catch {
  Fail 'login' $_.Exception.Message
  exit 1
}

$auth = @{
  Accept         = 'application/json'
  'X-Client'     = 'lanicenter'
  'Content-Type' = 'application/json'
  Authorization  = "Bearer $token"
}

$products = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/products?pageSize=20" -Headers $auth -Method Get
$productId = $null
$variantId = $null
foreach ($p in ($products.items | Where-Object { $_ })) {
  $inStock = $p.inStock -or (($p.stockTotal | ForEach-Object { $_ }) -gt 0)
  if (-not $inStock) { continue }
  $productId = $p.id
  foreach ($v in ($p.variants | Where-Object { $_ })) {
    if (($v.stock -gt 0) -and ($v.isAvailable -ne $false)) {
      $variantId = $v.id
      break
    }
  }
  if ($productId) { break }
}
if (-not $productId) {
  Fail 'in-stock product' 'none found'
  exit 1
}
Pass "product $productId variant=$variantId"

$cartBody = @{ productId = $productId; quantity = 1 }
if ($variantId) { $cartBody.variantId = $variantId }
$cartJson = $cartBody | ConvertTo-Json

function Ensure-Cart {
  Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/cart" -Method Put -Headers $auth -Body $cartJson | Out-Null
}

function Checkout-One([string]$Method) {
  Ensure-Cart
  $body = @{
    customerName = 'QA Smoke'
    phone        = '07700000099'
    governorate  = 'Erbil'
    district     = 'Center'
    landmark     = 'QA landmark'
    paymentMethod = $Method
    appChannel   = $true
    clientChannel = 'app'
  } | ConvertTo-Json
  $res = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/checkout" -Method Post -Headers $auth -Body $body
  $orders = @($res.orders)
  if ($orders.Count -eq 0 -and $res.order) { $orders = @($res.order) }
  if ($orders.Count -eq 0) { throw 'no order in checkout response' }
  return $orders[0]
}

# COD
try {
  $cod = Checkout-One 'COD'
  $codId = $cod.id
  if (-not $codId) { throw 'missing order id' }
  Pass "COD order $codId"
  $detail = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/orders/$codId" -Headers $auth -Method Get
  if ($detail.id -eq $codId -or ($detail | ConvertTo-Json).Contains($codId)) {
    Pass 'COD order readable'
  } else {
    Fail 'COD order readable'
  }
} catch {
  Fail 'COD checkout' $_.Exception.Message
}

# QI
try {
  $qi = Checkout-One 'QI'
  $qiId = $qi.id
  if (-not $qiId -or $qiId.Length -le 8) { throw 'invalid order id' }
  Pass "QI order $qiId"
  $ps = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/orders/$qiId/payment-status" -Headers $auth -Method Get
  $psJson = $ps | ConvertTo-Json -Compress
  if ($psJson -match 'paymentStatus|PENDING|PAID|status') {
    Pass 'QI payment-status endpoint'
  } else {
    Fail 'QI payment-status endpoint'
  }
} catch {
  Fail 'QI checkout' $_.Exception.Message
}

# ZAIN
try {
  $zain = Checkout-One 'ZAIN'
  $zainId = $zain.id
  if (-not $zainId -or $zainId.Length -le 8) { throw 'invalid order id' }
  Pass "ZAIN order $zainId"
  $ps = Invoke-RestWithRetry -Uri "$ApiBase/api/storefront/orders/$zainId/payment-status" -Headers $auth -Method Get
  $psJson = $ps | ConvertTo-Json -Compress
  if ($psJson -match 'paymentStatus|PENDING|PAID|status') {
    Pass 'ZAIN payment-status endpoint'
  } else {
    Fail 'ZAIN payment-status endpoint'
  }
} catch {
  Fail 'ZAIN checkout' $_.Exception.Message
}

# Auth gate
try {
  Invoke-WebRequest -Uri "$ApiBase/api/storefront/orders" -Headers @{ Accept = 'application/json'; 'X-Client' = 'lanicenter' } -Method Get -UseBasicParsing -ErrorAction Stop | Out-Null
  Fail 'orders require auth (401/403)' 'unexpected 2xx'
} catch {
  $code = $_.Exception.Response.StatusCode.value__
  if ($code -eq 401 -or $code -eq 403) {
    Pass 'orders require auth (401/403)'
  } else {
    Fail 'orders require auth (401/403)' "HTTP $code"
  }
}

Write-Host '---'
Write-Host "Passed: $pass  Failed: $fail"
if ($fail -gt 0) { exit 1 }
