function Invoke-AgentReflection {
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$AsObject
    )

    $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
    
    try {
        Write-Host ""
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host " AGENT REFLECTION (Processing Experience) 🧠" -ForegroundColor Magenta
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host ""
        
        # 1. Analyze Session
        Write-Host " • Analyzing session patterns..." -ForegroundColor White
        $analysis = python $sdkPath 'analyze-session' 2>&1 | ConvertFrom-Json
        
        if (-not $analysis.success) {
            Write-Warning "Analysis failed: $($analysis.error)"
            return
        }
        
        # 2. Extract Wisdom (Lesson Suggestions)
        Write-Host " • Extracting potential wisdom..." -ForegroundColor White
        $wisdom = python $sdkPath 'suggest-lessons' 2>&1 | ConvertFrom-Json
        
        if (-not $wisdom.success) {
            Write-Warning "Wisdom extraction failed: $($wisdom.error)"
            return
        }

        Write-Host ""
        
        # Display Insights
        if ($analysis.mcp_insights) {
            foreach ($insight in $analysis.mcp_insights) {
                Write-Host " 💡 Insight: $($insight.detail)" -ForegroundColor Cyan
                Write-Host "    → $($insight.suggestion)" -ForegroundColor DarkGray
                Write-Host ""
            }
        }
        
        # Display Suggestions
        if ($wisdom.suggestions -and $wisdom.suggestions.Count -gt 0) {
            Write-Host " 📜 NEW LESSONS IDENTIFIED:" -ForegroundColor Yellow
            foreach ($sug in $wisdom.suggestions) {
                Write-Host "    [$($sug.priority.ToUpper())] $($sug.suggested_title)" -ForegroundColor White
                Write-Host "    Template: $($sug.template)" -ForegroundColor DarkGray
                Write-Host ""
            }
            Write-Host "    (Use 'New-AgentLesson' to formalize these)" -ForegroundColor Green
        }
        else {
            Write-Host " No new unique lessons detected." -ForegroundColor DarkGray
        }
        
        Write-Host ""
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        
        if ($AsObject) {
            return @{ Analysis = $analysis; Wisdom = $wisdom }
        }
    }
    catch {
        Write-Error "Exception during reflection: $_"
    }
}
