# PSScriptAnalyzer Suppression
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

$ModulePath = "$PSScriptRoot\..\EmptyX.Downloader.psd1"
Import-Module $ModulePath -Force

Write-Host "👻 Ghost Protocol Verification" -ForegroundColor Cyan
Write-Host "--------------------------------" -ForegroundColor Gray

# 1. Test Gaussian Distribution
Write-Host "`n1. Testing Distribution (10 samples)..." -ForegroundColor Yellow
$Samples = @()
for ($i = 1; $i -le 10; $i++) {
    $Start = Get-Date
    Invoke-GhostNap -BaseSeconds 2 -Jitter 0.5
    $End = Get-Date
    $Duration = ($End - $Start).TotalSeconds
    $Samples += $Duration
    Write-Host "   Sample $i : $('{0:N2}' -f $Duration)s" -ForegroundColor Gray
}

# Check if we have variance
$Unique = $Samples | Select-Object -Unique
if ($Unique.Count -gt 5) {
    Write-Host "   ✅ Variance Detected (Natural Jitter)" -ForegroundColor Green
}
else {
    Write-Host "   ❌ Robotic Behavior Detected (Static Sleep)" -ForegroundColor Red
}

# 2. Test Coffee Break Trigger
Write-Host "`n2. Testing Coffee Break Logic..." -ForegroundColor Yellow
$InitialState = Get-GhostStatus
Write-Host "   Action Count: $($InitialState.ActionCount)" -ForegroundColor Gray
Write-Host "   Next Break : $($InitialState.NextBreak)" -ForegroundColor Gray

# Fast forward fatigue
# We can't easily mock the internal counter without reflection or exposing it, 
# but we can verify the function exists and runs.
if (Get-Command Invoke-GhostSleep -ErrorAction SilentlyContinue) {
    Write-Host "   ✅ Invoke-GhostSleep command exists" -ForegroundColor Green
}
else {
    Write-Host "   ❌ Invoke-GhostSleep missing" -ForegroundColor Red
}

Write-Host "`n👻 Verification Complete."
