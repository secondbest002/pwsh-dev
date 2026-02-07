
function Start-AgentSession {
    [CmdletBinding()]
    param(
        [string]$Model
    )

    Write-Host "🧠 Initializing Agent Session..." -ForegroundColor Cyan

    $args = @()
    if ($Model) {
        $args += "--model"
        $args += $Model
    }

    try {
        $result = Invoke-AgentSDK -Command "session-start" -Arguments $args
        
        $sess = $result.session
        Write-Host "✅ Session Started: $($sess.session_id)" -ForegroundColor Green
        Write-Host "   Model: $($sess.model)" -ForegroundColor DarkGray
        Write-Host "   Tier:  $($sess.tier)" -ForegroundColor DarkGray
        
        return $sess
    }
    catch {
        Write-Error "Failed to start session: $_"
    }
}
