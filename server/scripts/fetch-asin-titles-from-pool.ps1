# Build/refresh asin-titles.json from seed pool + Amazon og:title (no admin API).
param(
  [string]$PoolPath = (Join-Path $PSScriptRoot 'data\asin-bulk-catalog.json'),
  [string]$OutPath = (Join-Path $PSScriptRoot 'asin-titles.json'),
  [switch]$SkipAmazonFetch
)

$ErrorActionPreference = 'Stop'
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36'

function Clean-Title([string]$raw) {
  $t = $raw -replace '\s+', ' '
  $t = $t -replace '^Amazon\.com\s*:\s*', '' -replace '\s*:\s*Amazon\.com.*$', '' -replace '\s*\|\s*Amazon.*$', ''
  $t = $t -replace '\s*:\s*Cell Phones.*$', '' -replace '\s*:\s*Electronics\s*$', '' -replace '&amp;', '&'
  $t = $t.Trim().TrimEnd('.').Trim()
  if ($t.Length -gt 110) { $t = $t.Substring(0, 107).Trim() + '…' }
  return $t
}

if (-not (Test-Path $PoolPath)) { Write-Error "Missing pool $PoolPath"; exit 1 }
$pool = Get-Content $PoolPath -Raw | ConvertFrom-Json
$items = @($pool.items)
if (-not $items.Count) { Write-Error 'Pool has no items'; exit 1 }

$seedTitles = @{}
foreach ($it in $items) {
  $a = "$($it.asin)".Trim().ToUpper()
  if (-not $a) { continue }
  if (-not $seedTitles.ContainsKey($a)) {
    $seedTitles[$a] = Clean-Title "$($it.title)"
  }
}

$map = @{}
if (Test-Path $OutPath) {
  (Get-Content $OutPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object {
    $map[$_.Name.ToUpper()] = $_.Value
  }
}

Write-Host "poolAsins=$($seedTitles.Count) existingMap=$($map.Count)"

foreach ($asin in ($seedTitles.Keys | Sort-Object)) {
  if ($map.ContainsKey($asin) -and "$($map[$asin])".Length -gt 24 -and -not $SkipAmazonFetch) {
    Write-Host "SKIP $asin (cached)"
    continue
  }
  if ($SkipAmazonFetch) {
    $map[$asin] = $seedTitles[$asin]
    Write-Host "SEED $asin -> $($map[$asin])"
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
    if ($title) {
      $map[$asin] = Clean-Title $title
      Write-Host "OK $asin -> $($map[$asin])"
    } else {
      $map[$asin] = $seedTitles[$asin]
      Write-Host "FALLBACK $asin -> $($map[$asin])"
    }
  } catch {
    $map[$asin] = $seedTitles[$asin]
    Write-Host "FALLBACK $asin (404) -> $($map[$asin])"
  }
  Start-Sleep -Milliseconds 500
}

$map | ConvertTo-Json | Set-Content $OutPath -Encoding UTF8
Write-Host "saved=$($map.Count) -> $OutPath"
