. "$PSScriptRoot\buyer-device-smoke.ps1"
$dev = 'emulator-5554'
adb -s $dev shell am force-stop com.lanicenter.app | Out-Null
adb -s $dev shell am start -n com.lanicenter.app/.MainActivity | Out-Null
Start-Sleep 4
adb -s $dev shell am start -a android.intent.action.VIEW -d 'lanicenter://app/product/88ca70cc-3763-479c-acf6-0db475e95d5d' -n com.lanicenter.app/.MainActivity | Out-Null
Start-Sleep 10
$c = Get-PdpGalleryCounter -Dev $dev
Write-Host "Start: $(if ($c) { "$($c.Current)/$($c.Total)" } else { 'null' })"
Invoke-SwipeGalleryLeft -Dev $dev -Times 1
Start-Sleep 1
$c2 = Get-PdpGalleryCounter -Dev $dev
Write-Host "After left: $(if ($c2) { "$($c2.Current)/$($c2.Total)" } else { 'null' })"
Invoke-SwipeGalleryRight -Dev $dev -Times 1
Start-Sleep 1
$c3 = Get-PdpGalleryCounter -Dev $dev
Write-Host "After right: $(if ($c3) { "$($c3.Current)/$($c3.Total)" } else { 'null' })"
$ok = Invoke-SwipeToLastPdpSlide -Dev $dev -ExpectedTotal 2
Write-Host "SwipeToLast: $ok"
$c4 = Get-PdpGalleryCounter -Dev $dev
Write-Host "Final: $(if ($c4) { "$($c4.Current)/$($c4.Total)" } else { 'null' })"
