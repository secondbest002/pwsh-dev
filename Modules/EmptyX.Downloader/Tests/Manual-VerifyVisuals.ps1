# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Manual Verification for Phase 6 (Serene Visuals)
# Run this to verify the Safety UI implementation.

Write-Host "Please wait, Loading Module..." -ForegroundColor Cyan
Import-Module "$PSScriptRoot\..\EmptyX.Downloader.psd1" -Force

Write-Host "`n1. Testing 'Recovery Mode' (Red Box)..."
Write-DLStatus -Title "Recovery Mode Active" `
    -Message "Soft Ban detected. Operations halted." `
    -Reason "Instagram API sent 401 Unauthorized" `
    -Cooldown (New-TimeSpan -Hours 24) `
    -Type "Recovery"

Write-Host "`n2. Testing 'Warning' (Yellow Box)..."
Write-DLStatus -Title "Batch Cooldown" `
    -Message "Pausing to prevent rate limits." `
    -Cooldown (New-TimeSpan -Minutes 5) `
    -Type "Warning"

Write-Host "`n3. Testing 'Success' (Green Box)..."
Write-DLStatus -Title "Safety Check Passed" `
    -Message "Account status is clean." `
    -Type "Success"

Write-Host "`n󰹩 Visual Verification Complete." -ForegroundColor Magenta
