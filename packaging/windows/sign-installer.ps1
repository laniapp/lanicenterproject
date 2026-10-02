#Requires -Version 5.1
<#
.SYNOPSIS
  Authenticode-sign Lani Center Windows Setup.exe (and optionally app EXEs).

.DESCRIPTION
  SmartScreen "Unknown publisher" is fixed only by signing with a real
  Authenticode certificate from a public CA (DigiCert, Sectigo, SSL.com, etc.).
  Self-signed certificates do NOT clear SmartScreen.

  Required env (or parameters):
    LANI_WIN_PFX_PATH      Path to .pfx
    LANI_WIN_PFX_PASSWORD  PFX password
  Optional:
    LANI_WIN_TIMESTAMP_URL Default: http://timestamp.digicert.com

.EXAMPLE
  $env:LANI_WIN_PFX_PATH = 'D:\certs\lanicenter-codesign.pfx'
  $env:LANI_WIN_PFX_PASSWORD = '***'
  .\packaging\windows\sign-installer.ps1 -Files @(
    'D:\lanicenterproject\server\public\seller\releases\lanicenter-supplier-windows.exe'
  )
#>
param(
  [string[]]$Files = @(),
  [string]$PfxPath = $env:LANI_WIN_PFX_PATH,
  [string]$PfxPassword = $env:LANI_WIN_PFX_PASSWORD,
  [string]$TimestampUrl = $(if ($env:LANI_WIN_TIMESTAMP_URL) { $env:LANI_WIN_TIMESTAMP_URL } else { 'http://timestamp.digicert.com' })
)

$ErrorActionPreference = 'Stop'

function Find-SignTool {
  $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $roots = @(
    "${env:ProgramFiles(x86)}\Windows Kits\10\bin",
    "${env:ProgramFiles}\Windows Kits\10\bin"
  )
  foreach ($root in $roots) {
    if (-not (Test-Path $root)) { continue }
    $hit = Get-ChildItem $root -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
      Sort-Object FullName -Descending |
      Select-Object -First 1
    if ($hit) { return $hit.FullName }
  }
  return $null
}

if (-not $PfxPath -or -not (Test-Path $PfxPath)) {
  Write-Host @'
No Authenticode PFX configured.

SmartScreen shows "Unknown publisher" until you sign with a CA-issued code signing cert.

1) Buy an OV (or EV) code signing certificate (DigiCert / Sectigo / SSL.com / Azure Trusted Signing).
2) Export as .pfx with private key.
3) Set:
     $env:LANI_WIN_PFX_PATH = 'D:\path\to\lanicenter-codesign.pfx'
     $env:LANI_WIN_PFX_PASSWORD = 'your-password'
4) Re-run this script (or build-installer.ps1 which calls it when env is set).

Self-signed certificates will NOT make Windows show the app as trusted.
'@
  exit 2
}

if (-not $PfxPassword) {
  throw 'LANI_WIN_PFX_PASSWORD is required when signing.'
}

$signtool = Find-SignTool
if (-not $signtool) {
  Write-Host 'signtool.exe not found — installing Windows 10 SDK signing tools via Chocolatey…'
  if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    throw 'Install Windows SDK (signtool) or Chocolatey first.'
  }
  & choco install windows-sdk-10-version-2004-windbg -y --no-progress
  $signtool = Find-SignTool
  if (-not $signtool) { throw 'signtool.exe still not found after SDK install.' }
}

if ($Files.Count -eq 0) {
  throw 'Pass -Files with one or more .exe paths to sign.'
}

foreach ($f in $Files) {
  if (-not (Test-Path $f)) { throw "Missing file: $f" }
  Write-Host "Signing $f"
  & $signtool sign /fd SHA256 /td SHA256 /tr $TimestampUrl /f $PfxPath /p $PfxPassword /d "Lani Center" /du "https://lanicenter.com" $f
  if ($LASTEXITCODE -ne 0) { throw "signtool failed for $f (exit $LASTEXITCODE)" }
  & $signtool verify /pa /v $f
  if ($LASTEXITCODE -ne 0) { throw "signtool verify failed for $f" }
  Write-Host "OK signed: $f"
}

Write-Host 'All files signed.'
