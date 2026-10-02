$ErrorActionPreference = 'Stop'
$root = 'D:\lanicenterproject'
Write-Host "apps.json:" (Test-Path "$root\packaging\apps.json")
Write-Host "ps1:" (Test-Path "$root\packaging\windows\build-installer.ps1")
Write-Host "desktop-out:"
Get-ChildItem "$root\desktop-out" -ErrorAction SilentlyContinue | Format-Table Name, Length
$isccCandidates = @(
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "${env:ProgramFiles}\Inno Setup 6\ISCC.exe"
)
$iscc = $isccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
  Write-Host 'Installing Inno Setup via Chocolatey...'
  & choco install innosetup -y --no-progress
  $iscc = $isccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
Write-Host "ISCC: $iscc"
& "$root\packaging\windows\build-installer.ps1" -App all -RepoRoot $root
Write-Host '--- out ---'
Get-ChildItem "$root\packaging\out\windows" -ErrorAction SilentlyContinue | Format-Table Name, Length
Write-Host '--- published ---'
Get-ChildItem "$root\server\public\site\releases\*windows*.exe" -ErrorAction SilentlyContinue | Format-Table Name, Length
Get-ChildItem "$root\server\public\seller\releases\*windows*.exe" -ErrorAction SilentlyContinue | Format-Table Name, Length
Get-ChildItem "$root\server\public\staff\releases\*windows*.exe" -ErrorAction SilentlyContinue | Format-Table Name, Length
