# Verify public download/login surfaces (buyer public; supplier/admin expect 401 without auth).
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [string]$DownloadHost = 'https://download.lanicenter.com'
)

$ErrorActionPreference = 'Continue'
$pass = 0
$fail = 0

function Check([string]$Name, [string]$Url, [int[]]$OkStatus, [string[]]$ExtraCurlArgs = @()) {
  Write-Host -NoNewline ($Name.PadRight(36))
  try {
    $r = curl.exe -sI -L @ExtraCurlArgs $Url 2>$null
    $statusLine = ($r | Select-String '^HTTP/' | Select-Object -Last 1).Line
    if (-not $statusLine) { throw 'no response' }
    $code = [int]($statusLine -split '\s+')[1]
    if ($OkStatus -contains $code) {
      Write-Host "OK ($code)"
      $script:pass++
    } else {
      Write-Host "FAIL ($code)"
      $script:fail++
    }
  } catch {
    Write-Host 'FAIL'
    $script:fail++
  }
}

Write-Host '=== Download surface smoke ==='
Check 'Buyer APK (store)' 'https://lanicenter.com/download/apk' @(200)
Check 'Buyer APK (download)' "$DownloadHost/download/apk?app=buyer" @(200)
Check 'Supplier APK (auth)' "$DownloadHost/download/apk?app=supplier" @(401)
Check 'Admin APK (auth)' "$DownloadHost/download/apk?app=admin" @(401)
Check 'Download portal' "$DownloadHost/" @(200)
Check 'API health JSON' "$ApiBase/api/health" @(200) @('-H', 'Accept: application/json')

Write-Host ''
Write-Host "Surface smoke: $pass passed, $fail failed"
if ($fail -gt 0) { exit 1 }
