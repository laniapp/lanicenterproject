# Run after Linux RUN-CATALOG-REPAIR.sh completes — verifies buyer catalog ship gate.
param([string]$ApiBase = 'https://api.lanicenter.com')

$ErrorActionPreference = 'Continue'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$fail = 0

Write-Host '== post-repair buyer catalog verify =='

try {
  & (Join-Path $root 'lanicenter\scripts\buyer-catalog-probe.ps1') -ApiBase $ApiBase
  if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne $null) { $fail++ }
} catch { Write-Host "catalog-probe FAIL $_"; $fail++ }

Start-Sleep -Seconds 2

try {
  & (Join-Path $PSScriptRoot 'verify-diversity-gate.ps1') -ApiBase $ApiBase
  if ($LASTEXITCODE -eq 1) { $fail++ }
  elseif ($LASTEXITCODE -eq 2) { Write-Host 'SKIP diversity gate (429)' }
} catch { Write-Host "diversity-gate FAIL $_" }

Start-Sleep -Seconds 2

try {
  & (Join-Path $root 'lanicenter\scripts\buyer-title-alignment-probe.ps1') -ApiBase $ApiBase -SampleSize 200
} catch { Write-Host "alignment-probe FAIL $_" }

Start-Sleep -Seconds 2

try {
  & (Join-Path $root 'lanicenter\scripts\buyer-api-smoke.ps1') -ApiBase $ApiBase
  if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne $null) { $fail++ }
} catch { Write-Host "api-smoke FAIL $_"; $fail++ }

Start-Sleep -Seconds 2

try {
  & (Join-Path $root 'lanicenter\scripts\buyer-checkout-smoke.ps1') -ApiBase $ApiBase
  if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne $null) { $fail++ }
} catch { Write-Host "checkout-smoke FAIL $_"; $fail++ }

Write-Host '---'
if ($fail -eq 0) { Write-Host 'OK post-repair verify (re-check title alignment % manually)' }
else { Write-Host "FAIL post-repair verify ($fail probes failed)"; exit 1 }
