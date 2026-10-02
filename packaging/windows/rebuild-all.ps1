$ErrorActionPreference = 'Continue'
$env:Path = 'C:\src\flutter\bin;' + $env:Path
$root = 'D:\lanicenterproject'
$log = Join-Path $root 'desktop-win-rebuild.log'
"=== START $(Get-Date -Format o) ===" | Out-File $log -Encoding utf8
foreach ($app in @('lanicenter','lanicenter_supplier','lanicenter_admin')) {
  "`n=== $app windows ===" | Tee-Object -FilePath $log -Append
  Set-Location (Join-Path $root $app)
  & flutter pub get *>&1 | Tee-Object -FilePath $log -Append | Out-Null
  & flutter build windows --release *>&1 | Tee-Object -FilePath $log -Append
  "EXIT $app : $LASTEXITCODE" | Tee-Object -FilePath $log -Append
}
Set-Location $root
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'packaging\windows\build-installer.ps1') -App all *>&1 | Tee-Object -FilePath $log -Append
"=== DONE $(Get-Date -Format o) ===" | Tee-Object -FilePath $log -Append
