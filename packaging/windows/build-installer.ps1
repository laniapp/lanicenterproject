#Requires -Version 5.1
<#
.SYNOPSIS
  Build polished Windows Setup.exe installers (Inno Setup 6) for Lani Center apps.
.DESCRIPTION
  Prefer Setup EXE over MSI for consumer installs (wizard, shortcuts, uninstall).
  Usage:
    .\packaging\windows\build-installer.ps1 -App all
    .\packaging\windows\build-installer.ps1 -App buyer

  If LANI_WIN_PFX_PATH + LANI_WIN_PFX_PASSWORD are set, Setup EXEs are Authenticode-signed.
#>
param(
  [ValidateSet('buyer', 'supplier', 'admin', 'pos', 'all')]
  [string]$App = 'all',
  [string]$RepoRoot = ''
)

$ErrorActionPreference = 'Stop'

function Find-ISCC {
  $candidates = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles}\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  return $null
}

function Ensure-InnoSetup {
  $iscc = Find-ISCC
  if ($iscc) { return $iscc }
  Write-Host 'Inno Setup 6 not found — installing via Chocolatey…'
  if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    throw 'Chocolatey not found. Install Inno Setup 6 manually, then re-run.'
  }
  & choco install innosetup -y --no-progress
  $iscc = Find-ISCC
  if (-not $iscc) { throw 'Inno Setup installed but ISCC.exe not found.' }
  return $iscc
}

function Get-PubspecVersion([string]$pubspec) {
  $line = Select-String -Path $pubspec -Pattern '^version:\s*([^\s+]+)' | Select-Object -First 1
  if (-not $line) { return '0.0.0' }
  return $line.Matches[0].Groups[1].Value
}

function Join-Repo([string]$root, [string[]]$parts) {
  $p = $root
  foreach ($part in $parts) { $p = Join-Path $p $part }
  return $p
}

function Resolve-SourceDir([string]$root, $meta) {
  $release = Join-Repo $root @($meta.flutterDir, 'build', 'windows', 'x64', 'runner', 'Release')
  $exeName = $meta.binary + '.exe'
  if (Test-Path (Join-Path $release $exeName)) {
    return $release
  }

  $zipCandidates = @(
    (Join-Repo $root @($meta.publishDir, $meta.winZipName)),
    (Join-Repo $root @('desktop-out', $meta.winZipName)),
    (Join-Repo $root @('desktop-out', ($meta.flutterDir + '-windows.zip')))
  )
  foreach ($zip in $zipCandidates) {
    if (-not (Test-Path $zip)) { continue }
    $extract = Join-Path $env:TEMP ("lani-win-" + $meta.id)
    if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $extract -Force
    $exe = Get-ChildItem -Path $extract -Filter $exeName -Recurse | Select-Object -First 1
    if ($exe) { return $exe.Directory.FullName }
  }
  throw "No Windows release folder or zip found for $($meta.id)"
}

if (-not $RepoRoot) {
  $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

$appsPath = Join-Path $RepoRoot 'packaging\apps.json'
$apps = Get-Content $appsPath -Raw | ConvertFrom-Json
$iscc = Ensure-InnoSetup
$template = Get-Content (Join-Path $PSScriptRoot 'installer.iss.template') -Raw
$outRoot = Join-Path $RepoRoot 'packaging\out\windows'
$assets = Join-Path $PSScriptRoot 'assets'
$fallbackSetupIcon = Join-Path $assets 'setup.ico'
$wizardImage = Join-Path $assets 'wizard.bmp'
$wizardSmall = Join-Path $assets 'wizard-small.bmp'
foreach ($needed in @($fallbackSetupIcon, $wizardImage, $wizardSmall)) {
  if (-not (Test-Path $needed)) { throw "Missing packaging asset: $needed" }
}
New-Item -ItemType Directory -Force -Path $outRoot | Out-Null

$ids = if ($App -eq 'all') { @('buyer', 'supplier', 'admin', 'pos') } else { @($App) }
$builtFiles = @()

foreach ($id in $ids) {
  $meta = $apps.$id
  $version = Get-PubspecVersion (Join-Repo $RepoRoot @($meta.flutterDir, 'pubspec.yaml'))
  $source = Resolve-SourceDir $RepoRoot $meta

  $installFolder = switch ($id) {
    'buyer' { 'Buyer' }
    'supplier' { 'Supplier' }
    'admin' { 'Admin' }
    'pos' { 'POS' }
  }
  $outputBase = [IO.Path]::GetFileNameWithoutExtension($meta.outExe)

  # Prefer per-app brand ICO (supplier green / admin rose / buyer Ocean).
  $setupIcon = $fallbackSetupIcon
  if ($meta.setupIcon) {
    $candidate = Join-Repo $RepoRoot @($meta.setupIcon -split '[\\/]')
    if (Test-Path $candidate) { $setupIcon = $candidate }
  } elseif ($meta.winIcon) {
    $candidate = Join-Repo $RepoRoot @($meta.winIcon -split '[\\/]')
    if (Test-Path $candidate) { $setupIcon = $candidate }
  }

  Write-Host "==> Building $($meta.displayName) Setup $version"
  Write-Host "    Source: $source"
  Write-Host "    Icon:   $setupIcon"

  $iss = $template
  $iss = $iss.Replace('__DISPLAY_NAME__', $meta.displayName)
  $iss = $iss.Replace('__VERSION__', $version)
  $iss = $iss.Replace('__BINARY__', $meta.binary)
  $iss = $iss.Replace('__INNO_APP_ID__', $meta.innoAppId)
  $iss = $iss.Replace('__INSTALL_FOLDER__', $installFolder)
  $iss = $iss.Replace('__OUTPUT_DIR__', $outRoot)
  $iss = $iss.Replace('__OUTPUT_BASE__', $outputBase)
  $iss = $iss.Replace('__ICON_FILE__', $setupIcon)
  $iss = $iss.Replace('__WIZARD_IMAGE__', $wizardImage)
  $iss = $iss.Replace('__WIZARD_SMALL__', $wizardSmall)
  $iss = $iss.Replace('__SOURCE_DIR__', $source)

  $issPath = Join-Path $outRoot ("$id.iss")
  $utf8NoBom = New-Object System.Text.UTF8Encoding $false
  [IO.File]::WriteAllText($issPath, $iss, $utf8NoBom)

  & $iscc $issPath
  if ($LASTEXITCODE -ne 0) { throw "ISCC failed for $id" }

  $built = Join-Path $outRoot ($outputBase + '.exe')
  $publishDir = Join-Repo $RepoRoot @($meta.publishDir)
  New-Item -ItemType Directory -Force -Path $publishDir | Out-Null
  Copy-Item -Force $built (Join-Path $publishDir $meta.outExe)
  $versionedName = $meta.package + '-' + $version + '-windows-setup.exe'
  Copy-Item -Force $built (Join-Path $publishDir $versionedName)
  $builtFiles += (Join-Path $publishDir $meta.outExe)
  Write-Host "Published: $(Join-Path $publishDir $meta.outExe)"
}

if ($env:LANI_WIN_PFX_PATH -and $env:LANI_WIN_PFX_PASSWORD) {
  Write-Host 'Authenticode signing published Setup EXEs…'
  & (Join-Path $PSScriptRoot 'sign-installer.ps1') -Files $builtFiles
} else {
  Write-Host 'Skipping Authenticode sign (set LANI_WIN_PFX_PATH + LANI_WIN_PFX_PASSWORD to clear SmartScreen Unknown publisher).'
}

Write-Host 'Done.'
