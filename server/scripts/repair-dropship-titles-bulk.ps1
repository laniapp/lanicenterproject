# One-shot bulk title repair via POST /api/platform/dropship/repair-titles-bulk
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$mapPath = Join-Path $PSScriptRoot 'asin-titles.json'
if (-not (Test-Path $mapPath)) {
  Write-Error "Missing $mapPath"
}

$titles = Get-Content $mapPath -Raw | ConvertFrom-Json
$body = @{ titles = $titles; dryRun = [bool]$DryRun } | ConvertTo-Json -Depth 5

$login = Invoke-RestMethod -Uri "$ApiBase/api/platform/login" -Method Post `
  -Headers @{ Accept = 'application/json'; 'Content-Type' = 'application/json'; 'X-Client' = 'lanicenter-admin' } `
  -Body (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)

$h = @{
  Accept         = 'application/json'
  'Content-Type' = 'application/json'
  Authorization  = "Bearer $($login.token)"
  'X-Client'     = 'lanicenter-admin'
}

Write-Host "POST repair-titles-bulk dryRun=$DryRun titles=$($titles.PSObject.Properties.Count)"
$result = Invoke-RestMethod -Uri "$ApiBase/api/platform/dropship/repair-titles-bulk" -Method Post -Headers $h -Body $body
$result | ConvertTo-Json -Depth 5
