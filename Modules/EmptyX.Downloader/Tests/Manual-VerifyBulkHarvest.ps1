# Tests/Manual-VerifyBulkHarvest.ps1
# Verification script for the Instagram Bulk Harvest enhancement.

Import-Module "c:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader\EmptyX.Downloader.psd1" -Force

$Source = "firdaus" # Replace with a known account or use target from history
$Limit = 5

Write-Host "󰛉 Starting Manual Verification for Bulk Harvest..." -ForegroundColor Cyan
Write-Host "Target: @$Source (Limit: $Limit)" -ForegroundColor Gray

# 1. Test IGFollowings directly
Write-Host "`n[1] Testing Get-IGFollowings..." -ForegroundColor Cyan
$List = Get-IGFollowings -Username $Source -Limit $Limit
if ($List.Count -gt 0) {
    Write-Host "   󰄬 Successfully fetched $($List.Count) accounts." -ForegroundColor Green
}
else {
    Write-Warning "   󰅚 Failed to fetch accounts. Check session/cookies."
}

# 2. Test the Full Harvest Flow (Requires User Interaction)
Write-Host "`n[2] Testing Get-IGHarvest (Interactive)..." -ForegroundColor Cyan
Write-Host "   󰀦  ACTION: Select 1-2 accounts in fzf and proceed." -ForegroundColor DarkYellow

ig-harvest $Source -SkipDownloaded
