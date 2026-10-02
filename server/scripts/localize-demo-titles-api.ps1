# Apply curated en->ckb/ar title localization via platform API (mirrors localize-demo-titles.mjs).
param(
  [string]$ApiBase = 'https://api.lanicenter.com',
  [int]$DelayMs = 1500,
  [int]$PageSize = 100,
  [int]$StartPage = 1
)

$ErrorActionPreference = 'Continue'

$Colors = @{
  Black  = @{ ckb = 'ڕەش'; ar = 'أسود' }
  White  = @{ ckb = 'سپی'; ar = 'أبيض' }
  Red    = @{ ckb = 'سور'; ar = 'أحمر' }
  Blue   = @{ ckb = 'شین'; ar = 'أزرق' }
  Green  = @{ ckb = 'سەوز'; ar = 'أخضر' }
  Pink   = @{ ckb = 'پەمەیی'; ar = 'وردي' }
  Gray   = @{ ckb = 'خۆڵەمێشی'; ar = 'رمادي' }
  Grey   = @{ ckb = 'خۆڵەمێشی'; ar = 'رمادي' }
  Silver = @{ ckb = 'زیوی'; ar = 'فضي' }
  Gold   = @{ ckb = 'زەڕین'; ar = 'ذهبي' }
}

$Phrases = @(
  @('Wireless Headphones', 'هێدفۆنی بێتەل', 'سماعات رأس لاسلكية')
  @('Wireless Earbuds', 'گوێچکەی بێتەل', 'سماعات أذن لاسلكية')
  @('Wireless Mouse', 'ماوسی بێتەل', 'فأرة لاسلكية')
  @('Portable Charger', 'شارژەری هەڵگر', 'شاحن محمول')
  @('Fast Charging', 'شارژکردنی خێرا', 'شحن سريع')
  @('Power Bank', 'پاوەربانک', 'بنك طاقة')
  @('Compatible with', 'گونجاو لەگەڵ', 'متوافق مع')
  @('MacBook Pro', 'ماکبووک پرۆ', 'ماك بوك برو')
  @('Samsung Galaxy', 'سامسۆنگ گالاکسی', 'سامسونج غالاكسي')
  @('Smart Speaker', 'سپیکەری زیراڵا', 'مكبر صوت ذكي')
  @('Air Fryer', 'فرێی هەوا', 'قلاية هوائية')
  @('Galaxy Buds', 'گالاکسی بادز', 'غالاكسي بادز')
  @('AirPods Pro', 'ئێرپۆدز پرۆ', 'إيربودز برو')
  @('AirPods', 'ئێرپۆدز', 'إيربودز')
  @('Echo Dot', 'ئێکۆ دۆت', 'إيكو دوت')
  @('Kindle', 'کیندڵ', 'كيندل')
  @('Tablet', 'تابلێت', 'جهاز لوحي')
  @('Headphones', 'هێدفۆن', 'سماعات رأس')
  @('Earbuds', 'گوێچکە', 'سماعات أذن')
  @('Charger', 'شارژەر', 'شاحن')
  @('Speaker', 'سپیکەر', 'مكبر صوت')
  @('Mouse', 'ماوس', 'فأرة')
  @('Fire TV', 'فایر TV', 'فاير TV')
  @('Fire Stick', 'فایر ستیک', 'فاير ستик')
  @('iPhone', 'ئایفۆن', 'آيفون')
  @('iPad', 'ئایپاد', 'آيباد')
  @('MacBook', 'ماکبووک', 'ماك بوك')
  @('Pixel', 'پیکسڵ', 'بكسل')
  @('Ninja', 'نینجا', 'نينجا')
  @('Sony', 'سۆنی', 'سوني')
)

function Split-Color([string]$name) {
  if ($name -match '^(.*?)\s*[—–-]\s*([A-Za-z]+)\s*$') {
    return @{ base = $matches[1].Trim(); color = $matches[2] }
  }
  return @{ base = $name.Trim(); color = $null }
}

function Localize-Title([string]$en, [string]$locale) {
  $parts = Split-Color $en
  $out = $parts.base
  foreach ($p in $Phrases) {
    if ($out.Contains($p[0])) {
      $rep = if ($locale -eq 'ckb') { $p[1] } else { $p[2] }
      $out = $out.Replace($p[0], $rep)
    }
  }
  if ($parts.color -and $Colors.ContainsKey($parts.color)) {
    $c = $Colors[$parts.color][$locale]
    $out = "$out — $c"
  } elseif ($parts.color) {
    $out = "$out — $($parts.color)"
  }
  if ($out.Length -gt 180) { $out = $out.Substring(0, 177).Trim() + '…' }
  return $out
}

function Invoke-WithRetry {
  param([scriptblock]$Action, [int]$Max = 10)
  for ($i = 0; $i -lt $Max; $i++) {
    try { return & $Action } catch {
      if ($_.Exception.Message -notmatch '429|Too Many|rate') { throw }
      $wait = [Math]::Min(120000, 3000 * [Math]::Pow(2, $i))
      Write-Host "rate-limited; sleep ${wait}ms"
      Start-Sleep -Milliseconds $wait
    }
  }
  throw 'rate limit retries exhausted'
}

$loginUri = '{0}/api/platform/login' -f $ApiBase
$login = Invoke-WithRetry {
  Invoke-RestMethod -Uri $loginUri -Method Post -Headers @{
    Accept = 'application/json'; 'Content-Type' = 'application/json'; 'X-Client' = 'lanicenter-admin'
  } -Body (@{ email = 'qa-admin-smoke@lanicenter.local'; password = 'QaSmoke99!' } | ConvertTo-Json)
}
$h = @{
  Accept = 'application/json'; 'Content-Type' = 'application/json'
  Authorization = "Bearer $($login.token)"; 'X-Client' = 'lanicenter-admin'
}

$page = $StartPage
$updated = 0
$skipped = 0
$failed = 0
$total = 0

do {
  $listUri = '{0}/api/platform/dropship/products?page={1}&pageSize={2}' -f $ApiBase, $page, $PageSize
  $list = Invoke-WithRetry { Invoke-RestMethod -Uri $listUri -Headers $h }
  $total = [int]$list.total
  foreach ($item in $list.items) {
    $en = "$($item.nameEn)".Trim()
    if (-not $en) { continue }
    $ckb = Localize-Title $en 'ckb'
    $ar = Localize-Title $en 'ar'
    if ($ckb -eq "$($item.nameCkb)" -and $ar -eq "$($item.nameAr)") { $skipped++; continue }
    $body = @{ nameEn = $en; nameCkb = $ckb; nameAr = $ar } | ConvertTo-Json
    $putUri = '{0}/api/platform/dropship/products/{1}' -f $ApiBase, $item.id
    try {
      Invoke-WithRetry { Invoke-RestMethod -Uri $putUri -Method Put -Headers $h -Body $body | Out-Null }
      $updated++
      if ($updated % 25 -eq 0) { Write-Host "localized=$updated page=$page" }
    } catch { $failed++ }
    Start-Sleep -Milliseconds $DelayMs
  }
  $page++
} while (($page - 1) * $PageSize -lt $total -and $list.items.Count -gt 0)

Write-Host "DONE total=$total localized=$updated skipped=$skipped failed=$failed"
