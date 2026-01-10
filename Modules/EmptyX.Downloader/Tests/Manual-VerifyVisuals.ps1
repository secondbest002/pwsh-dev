# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Manual Verification for EXVS Visual Components
# Run this to verify the visual implementation.

Write-Host "Please wait, Loading Module..." -ForegroundColor Cyan
Import-Module "$PSScriptRoot\..\EmptyX.Downloader.psd1" -Force

# Get module for accessing internal functions
$Module = Get-Module EmptyX.Downloader

# ─────────────────────────────────────────────────────────────────────────────
# Phase Pipeline Tests
# ─────────────────────────────────────────────────────────────────────────────
Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Magenta
Write-Host " PHASE PIPELINE TESTS" -ForegroundColor Magenta
Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Magenta

Write-Host "1. Testing Phase Pipeline (Init)..."
& $Module { Write-DLPhase -CurrentPhase "Init" }
Start-Sleep -Milliseconds 300

Write-Host "`n2. Testing Phase Pipeline (Scan)..."
& $Module { Write-DLPhase -CurrentPhase "Scan" }
Start-Sleep -Milliseconds 300

Write-Host "`n3. Testing Phase Pipeline (Download)..."
& $Module { Write-DLPhase -CurrentPhase "Download" }
Start-Sleep -Milliseconds 300

Write-Host "`n4. Testing Phase Pipeline (Sort)..."
& $Module { Write-DLPhase -CurrentPhase "Sort" }
Start-Sleep -Milliseconds 300

Write-Host "`n5. Testing Phase Pipeline (Done)..."
& $Module { Write-DLPhase -CurrentPhase "Done" }
Start-Sleep -Milliseconds 300

# ─────────────────────────────────────────────────────────────────────────────
# Progress Bar Animation Tests (New in Phase 2)
# ─────────────────────────────────────────────────────────────────────────────
Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Magenta
Write-Host " PROGRESS BAR ANIMATION TESTS" -ForegroundColor Magenta
Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Magenta

Write-Host "6. Testing Progress Bar Animation (Simulated Download)..."
for ($i = 0; $i -le 24; $i += 3) {
    $Elapsed = $i * 2  # Simulate 2 seconds per 3 files
    & $Module { 
        param($c, $e)
        Write-DLProgressBar -Current $c -Total 24 -Message "@testuser" -ElapsedSeconds $e 
    } -c $i -e $Elapsed
    Start-Sleep -Milliseconds 400
}
& $Module { Write-DLProgressComplete }
Write-Host "Progress bar animation complete!"

# ─────────────────────────────────────────────────────────────────────────────
# File Ticker Animation Tests (New in Phase 3)
# ─────────────────────────────────────────────────────────────────────────────
Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Magenta
Write-Host " FILE TICKER ANIMATION TESTS" -ForegroundColor Magenta
Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Magenta

Write-Host "7. Testing File Ticker (Simulated File Download)..."
$Files = @()
$SimulatedFiles = @("photo_01.jpg", "video_001.mp4", "story_2024_03.mp4", "highlight_cover.jpg", "reel_trending.mp4")
foreach ($f in $SimulatedFiles) {
    & $Module { 
        param($completed, $current)
        Write-DLFileTicker -CompletedFiles $completed -CurrentFile $current 
    } -completed $Files -current $f
    Start-Sleep -Milliseconds 600
    $Files += $f
}
& $Module { Write-DLFileTicker -CompletedFiles $Files }
& $Module { Write-DLProgressComplete }
Write-Host "File ticker animation complete!"

# ─────────────────────────────────────────────────────────────────────────────
# Completion Box Tests
# ─────────────────────────────────────────────────────────────────────────────
Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Magenta
Write-Host " COMPLETION BOX TESTS (TROPHY STYLE)" -ForegroundColor Magenta
Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Magenta

Write-Host "6. Testing Trophy Box (Full Stats)..."
& $Module { Write-DLComplete -FilePath "F:\Instagram\test_user" -FileCount 48 -TotalSize 1258291200 -Duration "06m 32s" -DownloadSpeed "3.2 MB/s" }

Write-Host "`n7. Testing Trophy Box (Minimal)..."
& $Module { Write-DLComplete -FilePath "F:\YouTube\video123" -Duration "02m 15s" }

Write-Host "`n8. Testing Trophy Box (Files Only)..."
& $Module { Write-DLComplete -FilePath "F:\TikTok\user456" -FileCount 12 -Duration "01m 22s" }

# ─────────────────────────────────────────────────────────────────────────────
# Status Box Tests (Existing)
# ─────────────────────────────────────────────────────────────────────────────
Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Magenta
Write-Host " STATUS BOX TESTS" -ForegroundColor Magenta
Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Magenta

Write-Host "9. Testing 'Recovery Mode' (Red Box)..."
& $Module { 
    Write-DLStatus -Title "Recovery Mode Active" `
        -Message "Soft Ban detected. Operations halted." `
        -Reason "Instagram API sent 401 Unauthorized" `
        -Cooldown (New-TimeSpan -Hours 24) `
        -Type "Recovery"
}

Write-Host "`n10. Testing 'Warning' (Yellow Box)..."
& $Module {
    Write-DLStatus -Title "Batch Cooldown" `
        -Message "Pausing to prevent rate limits." `
        -Cooldown (New-TimeSpan -Minutes 5) `
        -Type "Warning"
}

Write-Host "`n11. Testing 'Success' (Green Box)..."
& $Module {
    Write-DLStatus -Title "Safety Check Passed" `
        -Message "Account status is clean." `
        -Type "Success"
}

Write-Host "`n󰹩 Visual Verification Complete." -ForegroundColor Magenta


