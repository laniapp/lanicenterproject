# Discover unique Amazon ASINs from prod dropship catalog, fetch og:title for each.
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$OutPath = (Join-Path $PSScriptRoot 'asin-titles.json')
)

$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36'

function Get-AsinFromItem($item) {
  if ("$($item.sourceUrl)" -match '/(?:dp|gp/product)/([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  if ("$($item.sourceExternalId)" -match '^([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  if ("$($item.image)" -match 'amz-([a-z0-9]{10})-') { return $matches[1].ToUpper() }
  return $null
}

function Clean-Title([string]$raw) {
  $t = $raw -replace '\s+', ' '
  $t = $t -replace '^Amazon\.com\s*:\s*', '' -replace '\s*:\s*Amazon\.com.*$', '' -replace '\s*\|\s*Amazon.*$', ''
  $t = $t -replace '\s*:\s*Cell Phones.*$', '' -replace '\s*:\s*Electronics\s*$', '' -replace '&amp;', '&'
  $t = $t.Trim().TrimEnd('.').Trim()
  if ($t.Length -gt 110) { $t = $t.Substring(0, 107).Trim() + '…' }
  return $t
}

# Discover ASINs via admin API
$login = Invoke-RestMethod -Uri "$ApiBase/api/platform/login" -Method Post `
  -Headers @{ Accept = 'application/json'; 'Content-Type' = 'application/json'; 'X-Client' = 'lanicenter-admin' } `
  -Body (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)
$h = @{ Accept = 'application/json'; Authorization = "Bearer $($login.token)"; 'X-Client' = 'lanicenter-admin' }

$asinSet = @{}
$page = 1
do {
  $list = Invoke-RestMethod -Uri "$ApiBase/api/platform/dropship/products?page=$page&pageSize=100" -Headers $h
  foreach ($item in $list.items) {
    $a = Get-AsinFromItem $item
    if ($a) { $asinSet[$a] = $true }
  }
  $page++
  $have = ($page - 1) * 100
} while ($have -lt [int]$list.total -and $list.items.Count -gt 0)

$asins = $asinSet.Keys | Sort-Object
Write-Host "discovered=$($asins.Count) products=$($list.total)"

# Merge with existing map (keep good entries)
$map = @{}
if (Test-Path $OutPath) {
  (Get-Content $OutPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object {
    $map[$_.Name.ToUpper()] = $_.Value
  }
}

foreach ($asin in $asins) {
  if ($map.ContainsKey($asin) -and "$($map[$asin])".Length -gt 20) {
    Write-Host "SKIP $asin (cached)"
    continue
  }
  try {
    $html = (Invoke-WebRequest -Uri "https://www.amazon.com/dp/$asin" -Headers @{
        'User-Agent'      = $UA
        'Accept-Language' = 'en-US,en;q=0.9'
      } -UseBasicParsing -TimeoutSec 30).Content
    $title = $null
    if ($html -match 'property="og:title"\s+content="([^"]+)"') { $title = $matches[1] }
    elseif ($html -match 'content="([^"]+)"\s+property="og:title"') { $title = $matches[1] }
    elseif ($html -match '<title[^>]*>([^<]+)</title>') { $title = $matches[1] }
    if ($title) {
      $map[$asin] = Clean-Title $title
      Write-Host "OK $asin -> $($map[$asin])"
    } else { Write-Host "FAIL $asin (no title)" }
  } catch { Write-Host "FAIL $asin $_" }
  Start-Sleep -Milliseconds 600
}

$map | ConvertTo-Json | Set-Content $OutPath -Encoding UTF8
Write-Host "saved=$($map.Count) -> $OutPath"
