# Ship perfect-finish APKs (buyer + supplier + admin): bump build, release build, publish, SCP artifacts.
# ONLY run after explicit user "publish" go-ahead.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts/ship-perfect-finish.ps1
#   powershell -ExecutionPolicy Bypass -File scripts/ship-perfect-finish.ps1 -ForceUpdate
#   powershell -ExecutionPolicy Bypass -File scripts/ship-perfect-finish.ps1 -SkipUpload
param(
  [switch]$ForceUpdate,
  [switch]$SkipUpload,
  [string]$RemoteHost = 'adminuser@100.109.172.92',
  [string]$SshKey = "$env:USERPROFILE\.ssh\id_ed25519_lanicenter"
)

$ErrorActionPreference = 'Stop'
$Root = 'D:\lanicenterproject'
$ssh = 'C:\Windows\System32\OpenSSH\ssh.exe'
$scp = 'C:\Windows\System32\OpenSSH\scp.exe'

function Bump-BuildNumber([string]$PubspecPath) {
  $raw = Get-Content $PubspecPath -Raw
  if ($raw -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)') {
    throw "Cannot parse version in $PubspecPath"
  }
  $name = $Matches[1]
  $build = [int]$Matches[2] + 1
  $next = "$name+$build"
  $updated = [regex]::Replace($raw, '(?m)^version:\s*\S+', "version: $next")
  # Preserve final newline
  if (-not $updated.EndsWith("`n")) { $updated += "`n" }
  [System.IO.File]::WriteAllText($PubspecPath, $updated.Replace("`r`n", "`n").Replace("`n", "`r`n"))
  Write-Host "Bumped $PubspecPath -> $next"
  return $next
}

$apps = @(
  @{ Key = 'buyer'; Dir = 'lanicenter' },
  @{ Key = 'supplier'; Dir = 'lanicenter_supplier' },
  @{ Key = 'admin'; Dir = 'lanicenter_admin' }
)

foreach ($a in $apps) {
  $dir = Join-Path $Root $a.Dir
  $pubspec = Join-Path $dir 'pubspec.yaml'
  $next = Bump-BuildNumber $pubspec
  $apiConst = Join-Path $dir 'lib\core\constants\api_constants.dart'
  if (Test-Path $apiConst) {
    $apiRaw = Get-Content $apiConst -Raw
    if ($apiRaw -match "static const String appVersion = '[^']+'") {
      $apiNext = [regex]::Replace(
        $apiRaw,
        "static const String appVersion = '[^']+'",
        "static const String appVersion = '$next'"
      )
      [System.IO.File]::WriteAllText(
        $apiConst,
        $apiNext.Replace("`r`n", "`n").Replace("`n", "`r`n")
      )
      Write-Host "Synced api_constants appVersion -> $next"
    }
  }
  Push-Location $dir
  try {
    Write-Host "==> flutter build apk --release ($($a.Key))"
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { throw "flutter build failed for $($a.Key)" }
  } finally {
    Pop-Location
  }
  $args = @(
    '-ExecutionPolicy', 'Bypass',
    '-File', (Join-Path $Root 'scripts\publish-apk.ps1'),
    '-App', $a.Key
  )
  if ($ForceUpdate) { $args += '-ForceUpdate' }
  & powershell @args
  if ($LASTEXITCODE -ne 0) { throw "publish-apk failed for $($a.Key)" }
}

if (-not $SkipUpload) {
  Write-Host '==> SCP release artifacts only (no full server rebuild)'
  foreach ($surface in @('site', 'seller', 'staff')) {
    $localRel = Join-Path $Root "server\public\$surface\releases"
    if (-not (Test-Path $localRel)) { continue }
    $remoteDir = "/var/lib/lanicenter/releases/$surface"
    & $ssh -i $SshKey -o IdentitiesOnly=yes $RemoteHost "mkdir -p $remoteDir"
    Get-ChildItem $localRel -File | ForEach-Object {
      Write-Host "    $($_.Name) -> $remoteDir/"
      & $scp -i $SshKey -o IdentitiesOnly=yes $_.FullName "${RemoteHost}:$remoteDir/"
    }
  }
}

Write-Host 'Ship perfect-finish complete.'
