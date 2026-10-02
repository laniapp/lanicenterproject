# Lani Center - wireless ADB (LAN forever, no Tailscale LAN steal)
#
# Permanent network rule (already applied once):
#   tailscale set --accept-routes=false
# That stops Tailscale from hijacking 192.168.1.0/24 so home Wi-Fi ADB works.
#
# Daily:
#   .\scripts\adb-phone.ps1            # connect 192.168.1.192:5555
#   .\scripts\adb-phone.ps1 scrcpy     # connect + mirror
# After phone reboot / unpaired:
#   Plug USB once -> .\scripts\adb-phone.ps1 arm
# Repair everything:
#   .\scripts\adb-phone.ps1 repair

param(
  [Parameter(Position = 0)]
  [ValidateSet('connect', 'arm', 'status', 'scrcpy', 'repair', 'install-startup')]
  [string]$Cmd = 'connect',

  [string]$PhoneIp = $env:LANI_PHONE_IP
)

$ErrorActionPreference = 'Continue'
if (-not $PhoneIp) { $PhoneIp = '192.168.1.192' }
$Port = 5555
$script:PhoneIp = $PhoneIp
$script:Target = "${PhoneIp}:${Port}"
$StateDir = Join-Path $env:LOCALAPPDATA 'LaniCenter'
$StateFile = Join-Path $StateDir 'adb-phone.json'

# Prefer Android SDK adb (not scrcpy's bundled copy)
$sdkAdb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (Test-Path $sdkAdb) {
  $env:Path = "$(Split-Path $sdkAdb -Parent);$env:Path"
}

function Save-State {
  param([hashtable]$Data)
  New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
  ($Data | ConvertTo-Json) | Set-Content -Path $StateFile -Encoding UTF8
}

function Get-OnlineDevice {
  adb devices | Select-String "`tdevice$" | ForEach-Object { ($_ -split "`t")[0].Trim() } | Where-Object { $_ }
}

function Ensure-TailscaleLanSafe {
  $ts = Get-Command tailscale -ErrorAction SilentlyContinue
  if (-not $ts) { return }
  try {
    $prefs = tailscale debug prefs 2>$null | Out-String
    if ($prefs -match '"RouteAll":\s*true') {
      Write-Host 'Fixing Tailscale: accept-routes=false (stops stealing home Wi-Fi)'
      tailscale set --accept-routes=false 2>$null | Out-Null
      Start-Sleep -Seconds 1
    }
  } catch {}
}

function Test-PhoneTcp {
  try {
    $r = Test-NetConnection -ComputerName $script:PhoneIp -Port $Port -WarningAction SilentlyContinue
    return [bool]$r.TcpTestSucceeded
  } catch { return $false }
}

function Invoke-Connect {
  Ensure-TailscaleLanSafe
  adb start-server 2>$null | Out-Null
  adb devices | Select-String 'offline|unauthorized' | ForEach-Object {
    $s = ($_ -split '\s+')[0]
    if ($s) { adb disconnect $s 2>$null | Out-Null }
  }
  Write-Host ("adb connect {0}" -f $script:Target)
  $out = adb connect $script:Target 2>&1 | Out-String
  Write-Host $out.Trim()
  Start-Sleep -Milliseconds 800
  $online = @(Get-OnlineDevice)
  if ($online.Count -gt 0) {
    Save-State @{
      phoneIp = $script:PhoneIp
      port = $Port
      lastOk = (Get-Date).ToString('o')
      serial = $online[0]
    }
    adb devices -l
    return $true
  }
  if (-not (Test-PhoneTcp)) {
    Write-Host ''
    Write-Host ("Phone {0} port {1} closed." -f $script:PhoneIp, $Port)
    Write-Host 'Phone rebooted or unpaired -> plug USB and run: .\scripts\adb-phone.ps1 arm'
  }
  adb devices -l
  return $false
}

function Invoke-Arm {
  Ensure-TailscaleLanSafe
  adb start-server 2>$null | Out-Null
  $usb = @(Get-OnlineDevice | Where-Object { $_ -notmatch ':' })
  if ($usb.Count -eq 0) {
    Write-Host 'No USB device. Plug phone, enable USB debugging, Allow this computer, then re-run arm.'
    adb devices -l
    exit 1
  }
  $serial = $usb[0]
  Write-Host ("Arming wireless on {0} -> tcpip {1}" -f $serial, $Port)
  adb -s $serial tcpip $Port
  Start-Sleep -Seconds 2
  $ipLine = adb -s $serial shell 'ip -f inet addr show wlan0 2>/dev/null | grep inet' 2>$null | Out-String
  if ($ipLine -match 'inet\s+(\d+\.\d+\.\d+\.\d+)') {
    $script:PhoneIp = $Matches[1]
    $script:Target = "{0}:{1}" -f $script:PhoneIp, $Port
    Write-Host ("Phone Wi-Fi IP: {0}" -f $script:PhoneIp)
  }
  if (-not (Invoke-Connect)) { exit 1 }
  Write-Host 'OK wireless. Unplug USB. Daily: .\scripts\adb-phone.ps1 scrcpy'
}

function Invoke-Repair {
  Write-Host '=== Lani ADB repair ==='
  Ensure-TailscaleLanSafe
  Write-Host 'Tailscale RouteAll should be false (LAN safe).'
  Write-Host ("Target: {0}" -f $script:Target)
  if (Test-PhoneTcp) {
    Write-Host ("Port {0} open - connecting..." -f $Port)
    if (Invoke-Connect) {
      Write-Host 'Repaired. Wireless ADB online.'
      return
    }
  }
  Write-Host ("Port {0} not open - need USB arm once." -f $Port)
  $usb = @(Get-OnlineDevice | Where-Object { $_ -notmatch ':' })
  if ($usb.Count -gt 0) {
    Invoke-Arm
    return
  }
  Write-Host ''
  Write-Host '1) Plug USB cable (data cable)'
  Write-Host '2) Phone: Allow USB debugging'
  Write-Host '3) Run:  .\scripts\adb-phone.ps1 arm'
  Write-Host '4) Then: .\scripts\adb-phone.ps1 scrcpy'
  exit 1
}

function Install-Startup {
  $startup = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
  $cmdPath = Join-Path $startup 'LaniAdbPhone.cmd'
  $scriptPath = Join-Path $PSScriptRoot 'adb-phone.ps1'
  $lines = @(
    '@echo off',
    'rem Keep Tailscale from stealing LAN + reconnect Honor ADB',
    'tailscale set --accept-routes=false >nul 2>&1',
    ('powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" connect' -f $scriptPath)
  )
  Set-Content -Path $cmdPath -Value $lines -Encoding ASCII
  Write-Host ("Installed login reconnect: {0}" -f $cmdPath)
}

switch ($Cmd) {
  'status' {
    Ensure-TailscaleLanSafe
    Write-Host ("Target: {0}" -f $script:Target)
    $pingOk = Test-Connection -ComputerName $script:PhoneIp -Count 1 -Quiet
    Write-Host ("Ping: {0}" -f $pingOk)
    Write-Host ("TCP {0}: {1}" -f $Port, (Test-PhoneTcp))
    Get-NetRoute -DestinationPrefix '192.168.1.0/24' -ErrorAction SilentlyContinue |
      Format-Table InterfaceAlias, NextHop, RouteMetric -AutoSize
    adb devices -l
  }
  'arm' { Invoke-Arm }
  'repair' { Invoke-Repair }
  'install-startup' { Install-Startup }
  'scrcpy' {
    if (-not (Invoke-Connect)) { exit 1 }
    $scrcpy = Get-Command scrcpy -ErrorAction SilentlyContinue
    if (-not $scrcpy) {
      Write-Host 'scrcpy not in PATH'
      exit 1
    }
    # Screen only — never forward phone audio to the PC; keep mirror above other windows.
    # Higher FPS over Wi‑Fi: cap size/bitrate, force H.264, skip mipmaps.
    Get-Process scrcpy -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    & scrcpy -s $script:Target --no-audio --always-on-top `
      --max-fps=60 --video-bit-rate=8M --max-size=1280 `
      --video-codec=h264 --no-mipmaps --print-fps
  }
  default {
    if (-not (Invoke-Connect)) { exit 1 }
  }
}
