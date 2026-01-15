# Manual Verification Script for YouTube Engine
# Supports Phase 3 of the overhaul.

$ModulePath = Join-Path $PSScriptRoot "..\EmptyX.Downloader.psd1"
Import-Module $ModulePath -Force

Write-SereneHeader "EmptyX.Downloader Verification" -Color "Cyan"

# 1. Check Dependencies
Write-SereneBox -Title "Dependency Check" -Content @(
    "yt-dlp: $(Test-YtDlpInstalled)",
    "aria2c: $(Test-Aria2cInstalled)"
)

# 2. Test Cases
$TestCases = @(
    @{ Name = "Single Video"; Url = "https://www.youtube.com/watch?v=baHgYVPaW-o"; Desc = "Short test video (YouTube Developers)" },
    @{ Name = "Music (Smart)"; Url = "https://www.youtube.com/watch?v=jfKfPfyJRdk"; Desc = "Lofi Girl (Should go to F:\Videos\Music\Lofi Girl)" },
    @{ Name = "Playlist"; Url = "https://www.youtube.com/playlist?list=PL123"; Desc = "Playlist Logic Check" }
)

foreach ($Test in $TestCases) {
    Write-Host "`n[TEST] $($Test.Name) - $($Test.Desc)" -ForegroundColor Yellow
    $Confirm = Read-Host "Run this test? [y/N]"
    if ($Confirm -match '^[Yy]') {
        Get-YouTube -Url $Test.Url -Force
    }
}
