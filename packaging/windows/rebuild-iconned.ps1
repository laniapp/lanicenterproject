$ErrorActionPreference = 'Stop'
& D:\lanicenterproject\packaging\windows\build-installer.ps1 -App all -RepoRoot D:\lanicenterproject
# Show icon resources roughly via file size change
Get-ChildItem D:\lanicenterproject\packaging\out\windows\*.exe | Format-Table Name,Length
Get-ChildItem D:\lanicenterproject\server\public\seller\releases\lanicenter-supplier-windows.exe,
               D:\lanicenterproject\server\public\staff\releases\lanicenter-admin-windows.exe,
               D:\lanicenterproject\server\public\site\releases\lanicenter-windows.exe |
  Format-Table Name,Length,LastWriteTime
