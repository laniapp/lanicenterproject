$ErrorActionPreference = 'Stop'
$env:Path = 'C:\src\flutter\bin;' + $env:Path
$root = 'D:\lanicenterproject'
$log = Join-Path $root 'desktop-admin-icon-rebuild.log'
"=== START $(Get-Date -Format o) ===" | Out-File $log -Encoding utf8

function Log($m) { $m | Tee-Object -FilePath $log -Append }

Log "Icon check:"
Get-Item "$root\packaging\windows\assets\setup.ico","$root\lanicenter_admin\windows\runner\resources\app_icon.ico" |
  ForEach-Object { Log ("  {0} len={1}" -f $_.FullName, $_.Length) }

Set-Location "$root\lanicenter_admin"
Log '=== flutter pub get ==='
& flutter pub get *>&1 | Tee-Object -FilePath $log -Append | Out-Null
if ($LASTEXITCODE -ne 0) { throw "pub get failed: $LASTEXITCODE" }

Log '=== flutter build windows --release ==='
& flutter build windows --release *>&1 | Tee-Object -FilePath $log -Append
if ($LASTEXITCODE -ne 0) { throw "flutter build windows failed: $LASTEXITCODE" }

Set-Location $root
Log '=== build-installer admin ==='
& powershell -NoProfile -ExecutionPolicy Bypass -File "$root\packaging\windows\build-installer.ps1" -App admin -RepoRoot $root *>&1 | Tee-Object -FilePath $log -Append
if ($LASTEXITCODE -ne 0) { throw "build-installer failed: $LASTEXITCODE" }

Log '--- result ---'
Get-ChildItem "$root\server\public\staff\releases\*windows*.exe" | ForEach-Object {
  Log ("  {0} {1} {2}" -f $_.Name, $_.Length, $_.LastWriteTime)
}
Log ("=== DONE $(Get-Date -Format o) ===")
