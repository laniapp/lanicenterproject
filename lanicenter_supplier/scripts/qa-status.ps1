# Supplier app QA gate — automated checks (Windows).
# Usage: powershell -ExecutionPolicy Bypass -File scripts/qa-status.ps1 [-SkipAdb]
param([switch]$SkipAdb)
$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$ver = (Select-String -Path pubspec.yaml -Pattern '^version:').Line.Split()[1]
Write-Host "=== Lani supplier QA status ($ver) ==="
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
Gate 'flutter test' { flutter test }
Gate 'API smoke (seller ops)' {
  powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'supplier-api-smoke.ps1') -ApiBase 'https://api.lanicenter.com'
}
Gate 'APK published' {
  if (-not (Test-Path (Join-Path $Root '..\server\public\seller\releases\lanicenter-supplier.apk'))) {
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
Write-Host 'Device-only: orders, products, chat, notifications, settings feel-check'
Write-Host 'Run: scripts/supplier-device-smoke.ps1 after adb connect'

if ($fail -gt 0) { exit 1 }
