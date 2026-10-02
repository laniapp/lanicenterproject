# Print buyer "fully perfect" gate status — automated vs device-only (Windows).
# Usage: powershell -ExecutionPolicy Bypass -File scripts/qa-status.ps1 [-SkipAdb]
param([switch]$SkipAdb)
$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$ver = (Select-String -Path pubspec.yaml -Pattern '^version:').Line.Split()[1]
Write-Host "=== Lani buyer QA status ($ver) ==="
Write-Host ''

$pass = 0
$fail = 0
function Gate([string]$Name, [scriptblock]$Cmd) {
  Write-Host -NoNewline ($Name.PadRight(28))
  try {
    & $Cmd | Out-Null
    if ($LASTEXITCODE -ne 0 -and $null -ne $LASTEXITCODE) { throw "exit $LASTEXITCODE" }
    Write-Host 'OK'
    $script:pass++
  } catch {
    Write-Host 'FAIL'
    $script:fail++
  }
}

Gate 'flutter analyze' { flutter analyze }
Gate 'flutter test (32+)' { flutter test }
Gate 'API smoke (9 checks)' {
  powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'buyer-api-smoke.ps1')
}
Gate 'Checkout COD+QI+ZAIN' {
  powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'buyer-checkout-smoke.ps1') -ApiBase 'https://api.lanicenter.com'
}
Gate 'Catalog probe (5024+)' {
  powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'buyer-catalog-probe.ps1') -ApiBase 'https://api.lanicenter.com'
}
Gate 'APK published' {
  if (-not (Test-Path (Join-Path $Root '..\server\public\site\releases\lanicenter.apk'))) {
    throw 'missing apk'
  }
}
if (-not $SkipAdb) {
  Gate 'ADB device online' {
    $found = $false
    adb devices | Select-Object -Skip 1 | ForEach-Object {
      if ($_ -match '\tdevice$') { $found = $true }
    }
    if (-not $found) { throw 'no device' }
  }
}

Write-Host ''
Write-Host "Automated: $pass passed, $fail failed"
Write-Host ''
Write-Host 'Device-only (manual checklist):'
Write-Host '  - Guest/auth, checkout UI, deep links, offline toast, RTL ckb/ar, PDP video'
Write-Host '  - Run: docs/qa-buyer-checklist.md after adb connect'
Write-Host '  - Or: scripts/buyer-device-smoke.ps1 (install + /orders deep link)'

$hasDevice = $false
adb devices | Select-Object -Skip 1 | ForEach-Object {
  if ($_ -match '\tdevice$') { $hasDevice = $true }
}
if (-not $hasDevice) {
  Write-Host ''
  Write-Host 'No device online. Plug in USB or run wireless adb pair/connect.'
}

if ($fail -gt 0) { exit 1 }
