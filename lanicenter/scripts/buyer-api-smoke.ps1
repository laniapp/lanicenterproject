# API-level smoke checks for buyer QA (no device required).
# Usage: powershell -ExecutionPolicy Bypass -File scripts/buyer-api-smoke.ps1 [-ApiBase url]
param(
  [string]$ApiBase = 'https://api.lanicenter.com'
)

$ErrorActionPreference = 'Stop'
$headers = @{
  Accept     = 'application/json'
  'X-Client' = 'lanicenter'
}

$checks = @(
  @{ Name = 'health'; Url = "$ApiBase/api/health"; Expect = 'online' },
  @{ Name = 'version'; Url = "$ApiBase/api/health"; Expect = 'publishedAppVersion' },
  @{ Name = 'discovery'; Url = "$ApiBase/api/storefront/discovery"; Expect = 'brand' },
  @{ Name = 'products'; Url = "$ApiBase/api/storefront/products?pageSize=1"; Expect = 'items' },
  @{ Name = 'payments'; Url = "$ApiBase/api/storefront/payment-methods"; Expect = 'COD' },
  @{ Name = 'payments_qi'; Url = "$ApiBase/api/storefront/payment-methods"; Expect = 'QI' },
  @{ Name = 'payments_zain'; Url = "$ApiBase/api/storefront/payment-methods"; Expect = 'ZAIN' },
  @{ Name = 'chrome'; Url = "$ApiBase/api/storefront/chrome"; Expect = 'languages' },
  @{ Name = 'order_protection'; Url = "$ApiBase/api/storefront/order-protection"; Expect = 'sections' }
)

$pass = 0
$fail = 0
Write-Host "Buyer API smoke -> $ApiBase"
foreach ($c in $checks) {
  try {
    $r = Invoke-RestMethod -Uri $c.Url -Headers $headers -Method Get
    $json = ($r | ConvertTo-Json -Compress -Depth 6)
    if ($json -match [regex]::Escape($c.Expect)) {
      Write-Host "OK $($c.Name)"
      $pass++
    } else {
      Write-Host "FAIL $($c.Name) (missing $($c.Expect))"
      $fail++
    }
  } catch {
    Write-Host "FAIL $($c.Name) ($($_.Exception.Message))"
    $fail++
  }
}
Write-Host "---"
Write-Host "Passed: $pass  Failed: $fail"
if ($fail -gt 0) { exit 1 }
