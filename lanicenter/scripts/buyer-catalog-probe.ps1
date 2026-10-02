# Catalog readiness probe — product count, dropship share, signed media + video sample.
# Usage: powershell -ExecutionPolicy Bypass -File scripts/buyer-catalog-probe.ps1 [-ApiBase url]
param(
  [string]$ApiBase = 'https://api.lanicenter.com'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_http-retry.ps1')

$headers = @{
  Accept     = 'application/json'
  'X-Client' = 'lanicenter'
}

Write-Host "Buyer catalog probe -> $ApiBase"

$health = Invoke-RestMethod -Uri "$ApiBase/api/health" -Headers $headers -Method Get
Write-Host "API: $($health.status)"

$page = Invoke-RestMethod -Uri "$ApiBase/api/storefront/products?pageSize=50" -Headers $headers -Method Get
$items = @($page.items)
if ($items.Count -eq 0) {
  Write-Error 'No products returned'
}

$total = $page.total
if (-not $total) { $total = $page.totalCount }
if (-not $total) { $total = $items.Count }
Write-Host "Catalog total (API): $total"

$dropship = ($items | Where-Object { $_.sourceStore -or $_.sourceUrl }).Count
Write-Host "Sample page dropship-tagged: $dropship / $($items.Count)"

$withImage = 0
$withVideo = 0
$signedVideo = 0
$sampleId = $null
$sampleImageUrl = $null
$sampleVideoUrl = $null
foreach ($p in $items) {
  $img = "$($p.imageUrl)$($p.image)$($p.thumb)"
  if ($img -match '/uploads/') { $withImage++ }
  $vid = "$($p.videoUrl)"
  if ($vid -and $vid -notmatch '^\s*$') {
    $withVideo++
    if ($vid -match '/uploads/.*\.mp4') { $signedVideo++ }
    if (-not $sampleId) {
      $sampleId = $p.id
      $sampleImageUrl = "$($p.image)"
      $sampleVideoUrl = $vid
    }
  }
}
Write-Host "Sample page signed images: $withImage / $($items.Count)"
Write-Host "Sample page with videoUrl: $withVideo / $($items.Count)"
Write-Host "Sample page signed mp4 videoUrl: $signedVideo / $($items.Count)"

$imageProbe = 'skip'
$videoProbe = 'skip'
if ($sampleImageUrl) {
  Write-Host "HTTP spot-check image..."
  $imageProbe = Test-MediaUrlOk -Uri $sampleImageUrl -MaxAttempts 2
  Write-Host "  image: $imageProbe"
}
if ($sampleVideoUrl) {
  Write-Host "HTTP spot-check video..."
  $videoProbe = Test-MediaUrlOk -Uri $sampleVideoUrl -MaxAttempts 2
  Write-Host "  video: $videoProbe"
}

if ($sampleId) {
  $detail = Invoke-RestMethod -Uri "$ApiBase/api/storefront/products/$sampleId" -Headers $headers -Method Get
  $dVid = "$($detail.videoUrl)"
  $dImg = "$($detail.imageUrl)$($detail.image)"
  Write-Host "PDP sample: $sampleId"
  Write-Host "  videoUrl: $(if ($dVid) { 'yes' } else { 'no' })"
  Write-Host "  signed image: $(if ($dImg -match '/uploads/') { 'yes' } else { 'no' })"
  Write-Host "  signed mp4: $(if ($dVid -match '/uploads/.*\.mp4') { 'yes' } else { 'no' })"
}

$search = Invoke-RestMethod -Uri "$ApiBase/api/storefront/products?q=phone&pageSize=5" -Headers $headers -Method Get
$searchCount = @($search.items).Count
Write-Host "Search q=phone: $searchCount hits"

$httpSkipped = ($imageProbe -eq 'rate_limited' -or $videoProbe -eq 'rate_limited')
$httpOk = ($imageProbe -eq 'ok' -and $videoProbe -eq 'ok')
$mediaGate = $httpOk -or $httpSkipped
$structuralMedia = ($withImage -eq $items.Count) -and ($withVideo -eq $items.Count) -and ($signedVideo -eq $items.Count)

$ok = ($total -ge 5000) -and $structuralMedia -and $mediaGate -and ($searchCount -gt 0)
Write-Host '---'
if ($ok) {
  if ($httpSkipped) {
    Write-Host 'OK catalog probe (count + signed media fields + search; HTTP skipped — rate limited)'
  } else {
    Write-Host 'OK catalog probe (count + signed media + HTTP + search)'
  }
} else {
  Write-Host 'FAIL catalog probe'
  if ($total -lt 5000) { Write-Host "  need >=5000 products (got $total)" }
  if (-not $structuralMedia) {
    Write-Host "  signed media fields incomplete (img $withImage, video $withVideo, mp4 $signedVideo / $($items.Count))"
  }
  if (-not $mediaGate) {
    Write-Host "  media HTTP spot-check failed (image=$imageProbe video=$videoProbe)"
  }
  if ($searchCount -le 0) { Write-Host '  search returned no hits' }
  exit 1
}
exit 0
