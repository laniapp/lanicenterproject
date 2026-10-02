$ErrorActionPreference = 'Continue'
$setup = 'D:\lanicenterproject\server\public\staff\releases\lanicenter-admin-windows.exe'
$dest = 'D:\lanicenterproject\packaging\out\test-install-admin'
$log = 'D:\lanicenterproject\packaging\out\admin-setup.log'
Write-Host "setup exists:" (Test-Path $setup) "size:" ((Get-Item $setup).Length)
if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$p = Start-Process -FilePath $setup -ArgumentList "/VERYSILENT","/NORESTART","/DIR=$dest","/LOG=$log" -Wait -PassThru
Write-Host "exit:" $p.ExitCode
if (Test-Path $log) { Write-Host '--- log ---'; Get-Content $log -Tail 50 }
Write-Host '--- exes ---'
Get-ChildItem $dest -Recurse -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_.FullName $_.Length }
Write-Host '--- top ---'
Get-ChildItem $dest -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_.Name $_.Length }
