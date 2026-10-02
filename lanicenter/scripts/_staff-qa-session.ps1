# Fetch QA bearer tokens for supplier/admin device smokes (prod API).
# Dot-source: . (Join-Path ... '_staff-qa-session.ps1')

. (Join-Path $PSScriptRoot '_http-retry.ps1')

$script:QaSmokeDeviceId = 'qa-smoke-device-001'

function Get-SupplierQaSession {
  param(
    [string]$ApiBase = 'https://api.lanicenter.com',
    [string]$Email = 'qa-supplier-smoke@lanicenter.local',
    [string]$Password = 'QaSmoke99!'
  )
  $flutterUa = 'LaniSupplier/1.0.20+21 (Flutter; android; qa-smoke)'
  $headers = @{
    Accept         = 'application/json'
    'Content-Type' = 'application/json'
    'X-Client'     = 'lanicenter-supplier-flutter'
    'User-Agent'   = $flutterUa
    'X-Device-Id'  = $script:QaSmokeDeviceId
  }
  $loginBody = @{ identifier = $Email; password = $Password } | ConvertTo-Json
  $login = Invoke-RestWithRetry -Uri "$ApiBase/api/auth/login-pass" -Method Post -Headers $headers -Body $loginBody
  if ($login.requires2FA) { throw 'Supplier QA account requires 2FA' }
  if ($login.requiresDeviceVerification) { throw 'Supplier QA account requires device OTP' }
  $token = [string]$login.token
  if (-not $token) { throw 'Supplier QA login returned no token' }
  return [pscustomobject]@{
    Token    = $token
    DeviceId = $script:QaSmokeDeviceId
    Email    = $Email
  }
}

function Get-AdminQaSession {
  param(
    [string]$ApiBase = 'https://api.lanicenter.com',
    [string]$Email = 'qa-admin-smoke@lanicenter.local',
    [string]$Password = 'QaSmoke99!'
  )
  $headers = @{
    Accept         = 'application/json'
    'Content-Type' = 'application/json'
    'X-Client'     = 'lanicenter-admin'
  }
  $loginBody = @{ email = $Email; password = $Password } | ConvertTo-Json
  $login = Invoke-RestWithRetry -Uri "$ApiBase/api/platform/login" -Method Post -Headers $headers -Body $loginBody
  if ($login.status -eq 'mfa_required') { throw 'Admin QA account requires MFA' }
  $token = [string]$login.token
  if (-not $token) { throw 'Admin QA login returned no token' }
  return [pscustomobject]@{
    Token    = $token
    DeviceId = $script:QaSmokeDeviceId
    Email    = $Email
  }
}

function Start-QaSessionActivity {
  param(
    [string]$Dev,
    [string]$PackageId,
    [string]$Activity,
    [string]$Token,
    [string]$DeviceId = $script:QaSmokeDeviceId,
    [string]$Route = ''
  )
  $safeToken = $Token -replace '"', ''
  $safeRoute = ($Route -replace '"', '').Trim()
  adb -s $Dev shell am force-stop $PackageId 2>&1 | Out-Null
  Start-Sleep -Milliseconds 400
  # Quote extras for Android shell so long JWTs are not truncated/split.
  if ($safeRoute) {
    adb -s $Dev shell am start -n $Activity -a android.intent.action.MAIN `
      --es lani_qa_token "`"$safeToken`"" `
      --es lani_qa_device "`"$DeviceId`"" `
      --es lani_qa_route "`"$safeRoute`"" 2>&1 | Out-Null
  } else {
    adb -s $Dev shell am start -n $Activity -a android.intent.action.MAIN `
      --es lani_qa_token "`"$safeToken`"" `
      --es lani_qa_device "`"$DeviceId`"" 2>&1 | Out-Null
  }
}
