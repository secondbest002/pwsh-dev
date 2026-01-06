# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Manual Verification for Phase 5 (Core Safety)
# Run this to verify the Safety Module is working correctly.

Write-Host "Please wait, Loading Module..." -ForegroundColor Cyan
Import-Module "$PSScriptRoot\..\EmptyX.Downloader.psd1" -Force

Write-Host "`n1. Checking Initial Status..." -ForegroundColor Yellow
$Initial = Get-SafetyStatus -Platform "Instagram"
Write-Host "   IsBlocked: $($Initial.IsBlocked)" -ForegroundColor Gray

Write-Host "`n2. Simulating SOFT BAN (24h)..." -ForegroundColor Yellow
New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "Manual Verification Test"
$Banned = Get-SafetyStatus -Platform "Instagram"

if ($Banned.IsBlocked) {
    Write-Host "   󰄬 Block Active!" -ForegroundColor Cyan
    Write-Host "   󰊯 Status: $($Banned.Status)" -ForegroundColor Magenta
    Write-Host "   󰁗 ETA:    $($Banned.EstimatedRecovery.ToString())" -ForegroundColor Cyan
} else {
    Write-Host "   󰅚 Block Failed!" -ForegroundColor Magenta
}

Write-Host "`n3. Testing Reset..." -ForegroundColor Yellow
Reset-SafetyStatus -Platform "Instagram"
$Reset = Get-SafetyStatus -Platform "Instagram"

if (-not $Reset.IsBlocked) {
    Write-Host "   󰄬 Reset Successful. Account is Clean." -ForegroundColor Cyan
} else {
    Write-Host "   󰅚 Reset Failed!" -ForegroundColor Magenta
}

Write-Host "`n󰝩 Verification Complete." -ForegroundColor Magenta
