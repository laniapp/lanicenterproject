# Publish a Flutter release APK into server/public release folders (Windows).
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('buyer', 'supplier', 'admin', 'pos')]
  [string]$App,
  [string]$ServerRoot = 'D:\lanicenterproject\server',
  [switch]$ForceUpdate
)

$ErrorActionPreference = 'Stop'
$apps = @{
  buyer = @{
    Root = 'D:\lanicenterproject\lanicenter'
    Subdir = 'site'
    Stable = 'lanicenter.apk'
    Prefix = 'lanicenter'
    Json = 'app-version.json'
  }
  supplier = @{
    Root = 'D:\lanicenterproject\lanicenter_supplier'
    Subdir = 'seller'
    Stable = 'lanicenter-supplier.apk'
    Prefix = 'lanicenter'
    Json = 'apk-version.json'
  }
  admin = @{
    Root = 'D:\lanicenterproject\lanicenter_admin'
    Subdir = 'staff'
    Stable = 'lanicenter-admin.apk'
    Prefix = 'lanicenter-admin'
    Json = 'apk-version.json'
  }
  pos = @{
    Root = 'D:\lanicenterproject\lanicenter_pos'
    Subdir = 'pos'
    Stable = 'lanicenter-pos.apk'
    Prefix = 'lanicenter-pos'
    Json = 'apk-version.json'
  }
}

$cfg = $apps[$App]
$root = $cfg.Root
$apkDir = Join-Path $root 'build\app\outputs\flutter-apk'
$candidates = @(
  (Join-Path $apkDir 'app-direct-release.apk'),
  (Join-Path $apkDir 'app-release.apk')
) + @(Get-ChildItem -Path $apkDir -Filter '*-release.apk' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
$src = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $src) {
  throw "Missing APK under $apkDir (tried app-direct-release.apk, app-release.apk, *-release.apk). Run flutter build apk --release in $root"
}
Write-Host "Using APK: $src"

$pubspec = Get-Content (Join-Path $root 'pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*(\S+)') { throw 'Could not read version from pubspec.yaml' }
$fullVer = $Matches[1]
$verName = ($fullVer -split '\+')[0]
$safeVer = $fullVer -replace '\+', '-'
if ($App -eq 'buyer') {
  $versioned = "$($cfg.Prefix)-$safeVer.apk"
} else {
  $versioned = "$($cfg.Prefix)-$verName.apk"
}

$destDir = Join-Path $ServerRoot "public\$($cfg.Subdir)\releases"
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
$destVersioned = Join-Path $destDir $versioned
$destStable = Join-Path $destDir $cfg.Stable
Copy-Item $src $destVersioned -Force
Copy-Item $src $destStable -Force

$forceJson = if ($ForceUpdate) { 'true' } else { 'false' }
$publishedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
# Prefer stable alias for downloads so interrupted versioned uploads never break installs.
$jsonObj = @{
  version = $fullVer
  versionName = $verName
  file = $cfg.Stable
  downloadName = $cfg.Stable
  forceUpdate = [bool]::Parse($forceJson)
  publishedAt = $publishedAt
}
$jsonPath = Join-Path $destDir $cfg.Json
$jsonText = ($jsonObj | ConvertTo-Json -Compress)
# No UTF-8 BOM — BOM breaks some JSON clients / CDN parsers.
[System.IO.File]::WriteAllText($jsonPath, $jsonText, (New-Object System.Text.UTF8Encoding $false))

Write-Host "Published $App -> $destVersioned"
Write-Host "Stable alias -> $destStable"
Write-Host "Version JSON -> $(Join-Path $destDir $cfg.Json)"
