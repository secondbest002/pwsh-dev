
function Stop-AgentSession {
    [CmdletBinding()]
    param()

    Write-Host "🏁 Finalizing Session..." -ForegroundColor Cyan

    try {
        $result = Invoke-AgentSDK -Command "session-end"
        $sess = $result.session
        
        # --- Generate Markdown Log (Fix for Amnesia) ---
        $logDir = "$HOME\Documents\PowerShell\.agent\memories\session_logs"
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
        
        $dateStr = Get-Date -Format "yyyy-MM-dd"
        $sessIdNum = $sess.session_id.Split("-")[1] # 20260201-001 -> 001
        $logFile = Join-Path $logDir "$dateStr-session-$sessIdNum.md"
        
        $md = @"
# Session Log: $($sess.session_id)
**Date**: $($sess.started_at)
**Model**: $($sess.model)
**Status**: $($sess.status)

## Summary
Session finalized automatically via AgentSDK.

## Metrics
- **Tasks**: $($sess.task_count)
- **Ended**: $($sess.ended_at)
"@

        $md | Set-Content -Path $logFile -Encoding utf8
        
        Write-Host "✅ Session Saved: $($sess.session_id)" -ForegroundColor Green
        Write-Host "📄 Log Created:   $logFile" -ForegroundColor Cyan
        Write-Host "   Ended At: $($sess.ended_at)" -ForegroundColor DarkGray
        Write-Host "   Status:   $($sess.status)" -ForegroundColor DarkGray
        
        return $sess
    }
    catch {
        Write-Error "Failed to stop session: $_"
    }
}
