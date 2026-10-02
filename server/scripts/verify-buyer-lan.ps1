# Verify buyer catalog via Tailscale LAN (bypasses api.lanicenter.com 429)
param(
  [string]$ApiBase = 'http://100.109.172.92:3010'
)

$ErrorActionPreference = 'Continue'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Write-Host "== buyer LAN verify -> $ApiBase =="

& (Join-Path $root 'server\scripts\verify-diversity-gate.ps1') -ApiBase $ApiBase
$div = $LASTEXITCODE

& (Join-Path $root 'lanicenter\scripts\buyer-catalog-probe.ps1') -ApiBase $ApiBase
$cat = $LASTEXITCODE

& (Join-Path $root 'lanicenter\scripts\buyer-title-alignment-probe.ps1') -ApiBase $ApiBase -SampleSize 100
$align = $LASTEXITCODE

& (Join-Path $root 'lanicenter\scripts\buyer-checkout-smoke.ps1') -ApiBase $ApiBase
$co = $LASTEXITCODE

Write-Host '---'
if ($div -eq 0 -and $cat -eq 0 -and $co -eq 0) {
  if ($align -ne 0) { Write-Host "WARN title alignment probe exit=$align (check % above)" }
  Write-Host 'OK buyer LAN verify'
  exit 0
}
Write-Host "LAN verify: diversity=$div catalog=$cat alignment=$align checkout=$co"
exit 1
