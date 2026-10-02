# Repair dropship titles via platform API (image ASIN is canonical).
# Throttled for apiLimiter (600 req / 15 min). ~1500ms delay ~ 400 PUTs/window.
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [int]$DelayMs = 1500,
  [int]$PageSize = 100,
  [int]$StartPage = 1
)

$ErrorActionPreference = 'Continue'
$mapPath = Join-Path $PSScriptRoot 'asin-titles.json'
if (-not (Test-Path $mapPath)) {
  Write-Error "Missing $mapPath - run fetch-asin-titles.ps1 first"
  exit 1
}

$titles = @{}
(Get-Content $mapPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object {
  $titles[$_.Name.ToUpper()] = $_.Value
}
Write-Host "titleMap=$($titles.Count)"

function Normalize-Title([string]$t) {
  $x = ($t -replace '\s+', ' ').Trim()
  $x = $x -replace '…+$', '' -replace '\.\.\.+$', '' -replace ':\s*Cell Phones.*$', '' -replace ':\s*Electronics\s*$', ''
  return $x.Trim().TrimEnd('.')
}

function Title-Matches([string]$have, [string]$want) {
  if ($have -eq $want) { return $true }
  $h = Normalize-Title $have
  $w = Normalize-Title $want
  if ($h -eq $w) { return $true }
  if ($h.Length -ge 40 -and $w.Length -ge 40 -and $h.Substring(0, 40) -eq $w.Substring(0, 40)) { return $true }
  return $false
}
function Get-AsinFromItem($item) {
  if ("$($item.image)" -match 'amz-([a-z0-9]{10})-') { return $matches[1].ToUpper() }
  if ("$($item.sourceUrl)" -match '/(?:dp|gp/product)/([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  if ("$($item.sourceExternalId)" -match '^([A-Z0-9]{10})') { return $matches[1].ToUpper() }
  return $null
}

function Invoke-WithRetry {
  param([scriptblock]$Action, [int]$Max = 10)
  for ($i = 0; $i -lt $Max; $i++) {
    try { return & $Action } catch {
      $msg = $_.Exception.Message
      if ($msg -notmatch '429|Too Many|rate') { throw }
      $wait = [Math]::Min(120000, 3000 * [Math]::Pow(2, $i))
      Write-Host "rate-limited; sleep ${wait}ms"
      Start-Sleep -Milliseconds $wait
    }
  }
  throw 'rate limit retries exhausted'
}

$loginUri = "$ApiBase/api/platform/login"
$loginBody = @{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json
$loginHeaders = @{
  Accept         = 'application/json'
  'Content-Type' = 'application/json'
  'X-Client'     = 'lanicenter-admin'
}

$login = Invoke-WithRetry { Invoke-RestMethod -Uri $loginUri -Method Post -Headers $loginHeaders -Body $loginBody }
$h = @{
  Accept         = 'application/json'
  'Content-Type' = 'application/json'
  Authorization  = "Bearer $($login.token)"
  'X-Client'     = 'lanicenter-admin'
}

$page = $StartPage
$updated = 0
$skipped = 0
$failed = 0
$noAsin = 0
$noTitle = 0
$total = 0

do {
  $listUri = '{0}/api/platform/dropship/products?page={1}&pageSize={2}' -f $ApiBase, $page, $PageSize
  $list = Invoke-WithRetry { Invoke-RestMethod -Uri $listUri -Headers $h }
  $total = [int]$list.total
  foreach ($item in $list.items) {
    $asin = Get-AsinFromItem $item
    if (-not $asin) { $noAsin++; continue }
    if (-not $titles.ContainsKey($asin)) { $noTitle++; continue }
    $want = $titles[$asin]
    if (Title-Matches "$($item.nameEn)" $want) { $skipped++; continue }
    $body = @{ nameEn = $want; nameCkb = $want; nameAr = $want } | ConvertTo-Json
    $putUri = '{0}/api/platform/dropship/products/{1}' -f $ApiBase, $item.id
    try {
      Invoke-WithRetry { Invoke-RestMethod -Uri $putUri -Method Put -Headers $h -Body $body | Out-Null }
      $updated++
      if ($updated % 25 -eq 0) { Write-Host "updated=$updated skipped=$skipped page=$page" }
    } catch {
      $failed++
      if ($failed -le 3) { Write-Host "FAIL $($item.id): $($_.Exception.Message)" }
    }
    Start-Sleep -Milliseconds $DelayMs
  }
  $page++
  $have = ($page - 1) * $PageSize
} while ($have -lt $total -and $list.items.Count -gt 0)

Write-Host "DONE total=$total updated=$updated skipped=$skipped noAsin=$noAsin noTitle=$noTitle failed=$failed"
