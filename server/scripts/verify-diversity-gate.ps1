# Fail if dropship catalog lacks demo-worthy ASIN diversity.
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [int]$MinUniqueImageAsins = 40
)

$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'lanicenter\scripts\_http-retry.ps1')

function Get-ImageAsin($item) {
  if ("$($item.image)" -match 'amz-([a-z0-9]{10})-') { return $matches[1].ToUpper() }
  return $null
}

try {
$h = @{ Accept = 'application/json'; 'X-Client' = 'lanicenter-admin' }
$login = Invoke-RestWithRetry -Uri "$ApiBase/api/platform/login" -Method Post `
  -Headers @{ Accept = 'application/json'; 'Content-Type' = 'application/json'; 'X-Client' = 'lanicenter-admin' } `
  -Body (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)
$h['Authorization'] = "Bearer $($login.token)"

$imageAsins = @{}
$page = 1
$total = 0
do {
  Start-Sleep -Milliseconds 500
  $list = Invoke-RestWithRetry -Uri "$ApiBase/api/platform/dropship/products?page=$page&pageSize=100" -Headers $h
  $total = [int]$list.total
  foreach ($item in $list.items) {
    $ia = Get-ImageAsin $item
    if ($ia) {
      if (-not $imageAsins.ContainsKey($ia)) { $imageAsins[$ia] = 0 }
      $imageAsins[$ia]++
    }
  }
  $page++
} while (($page - 1) * 100 -lt $total)

$unique = $imageAsins.Count
$per = if ($unique -gt 0) { [math]::Round($total / $unique) } else { 0 }
Write-Host "dropship total=$total uniqueImageAsins=$unique (~$per per bucket)"
Write-Host "gate: need uniqueImageAsins >= $MinUniqueImageAsins"

if ($unique -lt $MinUniqueImageAsins) {
  Write-Host "FAIL diversity gate"
  exit 1
}
Write-Host 'OK diversity gate'
exit 0
} catch {
  if ($_.Exception.Message -match '429|Too many|rate') {
    Write-Host 'SKIP diversity gate — API rate limited; retry after ~15 min'
    exit 2
  }
  throw
}
