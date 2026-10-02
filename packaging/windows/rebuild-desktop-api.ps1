$ErrorActionPreference = 'Stop'
$flutter = 'C:\Users\raman\Documents\programs\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) {
  $flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
}
if (-not $flutter) { throw 'flutter not found' }
Write-Host "Flutter: $flutter"

function Build-App($dir) {
  Push-Location $dir
  try {
    Write-Host "==> $dir"
    Get-Content .\.env | Select-String 'API_BASE'
    & $flutter pub get
    if ($LASTEXITCODE -ne 0) { throw "pub get failed $dir" }
    & $flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw "build windows failed $dir" }
    $envPath = Join-Path $dir 'build\windows\x64\runner\Release\data\flutter_assets\.env'
    Write-Host "Baked .env:"
    Get-Content $envPath | Select-String 'API_BASE'
  } finally {
    Pop-Location
  }
}

Build-App 'D:\lanicenterproject\lanicenter_supplier'
Build-App 'D:\lanicenterproject\lanicenter_admin'
Build-App 'D:\lanicenterproject\lanicenter'

Write-Host 'Building Setup installers…'
& D:\lanicenterproject\packaging\windows\build-installer.ps1 -App all -RepoRoot D:\lanicenterproject
Write-Host 'DONE'
