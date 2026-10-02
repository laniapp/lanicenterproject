# Shared REST helper — retries transient 429/502/503 from prod rate limits.
function Invoke-RestWithRetry {
  param(
    [Parameter(Mandatory)]
    [string]$Uri,
    [string]$Method = 'Get',
    [hashtable]$Headers = @{},
    [string]$Body,
    [int]$MaxAttempts = 6
  )

  for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    try {
      $params = @{
        Uri         = $Uri
        Method      = $Method
        Headers     = $Headers
        ErrorAction = 'Stop'
      }
      if ($Body) { $params.Body = $Body }
      return Invoke-RestMethod @params
    } catch {
      $code = $null
      if ($_.Exception.Response) {
        $code = [int]$_.Exception.Response.StatusCode.value__
      }
      $retryable = $code -in 429, 502, 503
      if ($retryable -and $attempt -lt $MaxAttempts) {
        $wait = [Math]::Min(90, 8 * $attempt)
        Write-Host "  HTTP $code - retry $attempt/$MaxAttempts in ${wait}s"
        Start-Sleep -Seconds $wait
        continue
      }
      throw
    }
  }
}

function Test-MediaUrlOk {
  param(
    [Parameter(Mandatory)]
    [string]$Uri,
    [int]$MaxAttempts = 3
  )

  $saw429 = $false
  for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    try {
      $head = Invoke-WebRequest -Uri $Uri -Method Head -UseBasicParsing -TimeoutSec 20
      if ($head.StatusCode -eq 200) { return 'ok' }
    } catch {
      $code = $null
      if ($_.Exception.Response) {
        $code = [int]$_.Exception.Response.StatusCode.value__
      }
      if ($code -eq 429) { $saw429 = $true }
      if ($code -in 429, 502, 503 -and $attempt -lt $MaxAttempts) {
        $wait = [Math]::Min(30, 4 * $attempt)
        Write-Host "  media HEAD $code - retry $attempt/$MaxAttempts in ${wait}s"
        Start-Sleep -Seconds $wait
        continue
      }
    }

    try {
      $status = [int](curl.exe -sI -r 0-0 -w '%{http_code}' -o NUL $Uri 2>$null)
      if ($status -in 200, 206) { return 'ok' }
      if ($status -eq 429) { $saw429 = $true }
    } catch {
      # fall through
    }

    if ($attempt -lt $MaxAttempts) {
      Start-Sleep -Seconds (2 * $attempt)
    }
  }

  if ($saw429) { return 'rate_limited' }
  return 'fail'
}
