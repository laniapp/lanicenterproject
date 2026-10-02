# Audit dropship catalog ASIN diversity via admin API (no SSH/DB required).
param([string]$ApiBase = 'https://api.lanicenter.com')

$ErrorActionPreference = 'Stop'

function Get-ImageAsin($item) {
  if ("$($item.image)" -match 'amz-([a-z0-9]{10})-') { return $matches[1].ToUpper() }
  return $null
}

function Get-SourceAsin($item) {
  if ("$($item.sourceUrl)" -match '/(?:dp|gp/product)/([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  if ("$($item.sourceExternalId)" -match '^([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  return $null
}

$login = Invoke-RestMethod -Uri "$ApiBase/api/platform/login" -Method Post `
  -Headers @{ Accept = 'application/json'; 'Content-Type' = 'application/json'; 'X-Client' = 'lanicenter-admin' } `
  -Body (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)

$h = @{
  Accept         = 'application/json'
  Authorization  = "Bearer $($login.token)"
  'X-Client'     = 'lanicenter-admin'
}

$imageAsins = @{}
$sourceAsins = @{}
$page = 1
$total = 0

do {
  Start-Sleep -Milliseconds 600
  $list = Invoke-RestMethod -Uri "$ApiBase/api/platform/dropship/products?page=$page&pageSize=100" -Headers $h
  $total = [int]$list.total
  foreach ($item in $list.items) {
    $ia = Get-ImageAsin $item
    $sa = Get-SourceAsin $item
    if ($ia) {
      if (-not $imageAsins.ContainsKey($ia)) { $imageAsins[$ia] = 0 }
      $imageAsins[$ia]++
    }
    if ($sa) {
      if (-not $sourceAsins.ContainsKey($sa)) { $sourceAsins[$sa] = 0 }
      $sourceAsins[$sa]++
    }
  }
  $page++
} while (($page - 1) * 100 -lt $total)

Write-Host "dropship total=$total"
Write-Host "uniqueImageAsins=$($imageAsins.Count) uniqueSourceAsins=$($sourceAsins.Count)"
Write-Host '--- top image ASIN buckets ---'
$imageAsins.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
  Write-Host "$($_.Name)=$($_.Value)"
}

$poolPath = Join-Path $PSScriptRoot 'data\asin-bulk-catalog.json'
if (Test-Path $poolPath) {
  $pool = Get-Content $poolPath -Raw | ConvertFrom-Json
  $poolAsins = @{}
  foreach ($it in @($pool.items)) {
    $a = "$($it.asin)".ToUpper()
    if ($a) { if (-not $poolAsins.ContainsKey($a)) { $poolAsins[$a] = 0 }; $poolAsins[$a]++ }
  }
  Write-Host "--- seed pool: items=$($pool.items.Count) uniqueAsins=$($poolAsins.Count) ---"
}

if ($imageAsins.Count -lt 100) {
  $per = [math]::Round($total / [math]::Max(1, $imageAsins.Count))
  Write-Host "WARN: low ASIN diversity - demo catalog repeats ~$per products per image ASIN"
  Write-Host 'Expand server/scripts/data/asin-bulk-catalog.json with approved import ASINs, then re-seed on Linux after SSH auth.'
}
