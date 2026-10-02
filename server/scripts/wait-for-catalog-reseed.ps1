# Poll LAN dropship catalog until diversity gate passes, then run full buyer verify.
param(
  [string]$ApiBase = 'http://100.109.172.92:3010',
  [int]$MinUniqueImageAsins = 40,
  [int]$IntervalSec = 120,
  [int]$MaxWaitMin = 180
)

$ErrorActionPreference = 'Stop'
$scriptDir = $PSScriptRoot
$deadline = (Get-Date).AddMinutes($MaxWaitMin)
$attempt = 0
$baselineTotal = $null
$prevTotal = $null

Write-Host "Watching $ApiBase for uniqueImageAsins >= $MinUniqueImageAsins (every ${IntervalSec}s, max ${MaxWaitMin}m)"

function Get-StorefrontTotal {
  param([string]$Base)
  $h = @{ Accept = 'application/json'; 'X-Client' = 'lanicenter' }
  $r = Invoke-RestMethod -Uri "$Base/api/storefront/products?pageSize=1" -Headers $h -TimeoutSec 15
  return [int]$r.total
}

while ((Get-Date) -lt $deadline) {
  $attempt++
  Write-Host "`n--- poll #$attempt $(Get-Date -Format 'HH:mm:ss') ---"
  try {
    $storeTotal = Get-StorefrontTotal -Base $ApiBase
    if ($null -eq $baselineTotal) { $baselineTotal = $storeTotal }
    if ($null -ne $prevTotal -and $storeTotal -ne $prevTotal) {
      Write-Host "storefront total changed: $prevTotal -> $storeTotal"
    }
    if ($storeTotal -lt ($baselineTotal * 0.5)) {
      Write-Host "RESEED IN PROGRESS (catalog wipe/seed detected; was $baselineTotal, now $storeTotal)"
    } elseif ($storeTotal -gt $baselineTotal) {
      Write-Host "catalog growing: $storeTotal (baseline $baselineTotal)"
    } else {
      Write-Host "storefront total=$storeTotal (unchanged)"
    }
    $prevTotal = $storeTotal
  } catch {
    Write-Host "WARN: storefront total probe failed: $($_.Exception.Message)"
  }
  & (Join-Path $scriptDir 'verify-diversity-gate.ps1') -ApiBase $ApiBase -MinUniqueImageAsins $MinUniqueImageAsins
  if ($LASTEXITCODE -eq 0) {
    Write-Host 'Diversity gate passed - running full buyer LAN verify...'
    & (Join-Path $scriptDir 'verify-buyer-lan.ps1') -ApiBase $ApiBase
    exit $LASTEXITCODE
  }
  if ($LASTEXITCODE -eq 2) {
    Write-Host 'Rate limited - backing off 5 min'
    Start-Sleep -Seconds 300
    continue
  }
  Start-Sleep -Seconds $IntervalSec
}

Write-Host "Timeout after ${MaxWaitMin}m - reseed may still be running on Linux"
exit 1
