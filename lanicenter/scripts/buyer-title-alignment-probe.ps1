# Sample title↔image ASIN alignment across storefront catalog.
param([string]$ApiBase = 'https://api.lanicenter.com', [int]$SampleSize = 200)

$ErrorActionPreference = 'Stop'
$mapPath = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'server\scripts\asin-titles.json'
$titles = @{}
if (Test-Path $mapPath) {
  (Get-Content $mapPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object {
    $titles[$_.Name.ToUpper()] = $_.Value
  }
}

function Get-ImageAsin($item) {
  $img = "$($item.imageUrl)$($item.image)$($item.thumb)"
  if ($img -match 'amz-([a-z0-9]{10})-') { return $matches[1].ToUpper() }
  return $null
}

function Normalize-Title([string]$t) {
  $x = ($t -replace '\s+', ' ').Trim()
  $x = $x -replace '…+$', '' -replace '\.\.\.+$', '' -replace ':\s*Cell Phones.*$', '' -replace ':\s*Electronics\s*$', ''
  $x = $x -replace '\s*\|\s*Amazon.*$', '' -replace '\s*-\s*Amazon\.com.*$', ''
  return $x.Trim().TrimEnd('.')
}

function Title-Matches([string]$have, [string]$want) {
  if ($have -eq $want) { return $true }
  $h = Normalize-Title $have
  $w = Normalize-Title $want
  if ($h -eq $w) { return $true }
  $n = [Math]::Min(40, [Math]::Min($h.Length, $w.Length))
  if ($n -ge 24 -and $h.Substring(0, $n) -eq $w.Substring(0, $n)) { return $true }
  return $false
}

$h = @{ Accept = 'application/json'; 'X-Client' = 'lanicenter' }
try {
  $page = Invoke-RestMethod -Uri "$ApiBase/api/storefront/products?pageSize=$SampleSize" -Headers $h
} catch {
  Write-Host "FAIL storefront probe: $($_.Exception.Message)"
  exit 1
}
$items = @($page.items)
$total = [int]$page.total

$withAsin = 0
$aligned = 0
$mismatch = 0
$noMap = 0
$examples = @()

foreach ($p in $items) {
  $asin = Get-ImageAsin $p
  if (-not $asin) { continue }
  $withAsin++
  $name = "$($p.nameEn)".Trim()
  if (-not $titles.ContainsKey($asin)) { $noMap++; continue }
  $want = $titles[$asin]
  if (Title-Matches $name $want) { $aligned++ }
  else {
    $mismatch++
    if ($examples.Count -lt 5) {
      $examples += [pscustomobject]@{
        asin = $asin
        have = (Normalize-Title $name).Substring(0, [Math]::Min(60, (Normalize-Title $name).Length))
        want = (Normalize-Title $want).Substring(0, [Math]::Min(60, (Normalize-Title $want).Length))
      }
    }
  }
}

Write-Host "Catalog total: $total"
Write-Host "Sample: $($items.Count) | withImageAsin: $withAsin | aligned: $aligned | mismatch: $mismatch | noTitleMap: $noMap"
if ($withAsin -gt 0) {
  $pct = [Math]::Round(100 * $aligned / $withAsin, 1)
  Write-Host "Alignment (fuzzy sample): $pct%"
  if ($pct -lt 90) { exit 1 }
}
foreach ($e in $examples) {
  Write-Host "  MISMATCH $($e.asin): have='$($e.have)' want='$($e.want)'"
}
