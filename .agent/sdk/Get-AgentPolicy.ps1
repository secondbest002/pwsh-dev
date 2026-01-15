function Get-AgentPolicy {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$ActiveFile,

        [Parameter()]
        [string]$Command,

        [Parameter()]
        [switch]$AsObject
    )

    $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
    $args = @('get-active-policy')

    if ($ActiveFile) {
        $args += @('--active-file', $ActiveFile)
    }
    if ($Command) {
        $args += @('--command', $Command)
    }

    try {
        # Execute Python SDK
        $result = python $sdkPath @args 2>&1

        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to get policy: $result"
            return
        }

        # Parse JSON result
        $json = $result | ConvertFrom-Json

        if (-not $json.success) {
            Write-Error "Policy retrieval failed: $($json.error)"
            return
        }

        if ($AsObject) {
            return $json.policy
        }

        # Format output
        $policy = $json.policy
        
        Write-Host ""
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host " DYNAMIC GOVERNANCE POLICY 🧠" -ForegroundColor Cyan
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host ""
        
        # Persona & Context
        Write-Host "Context: " -NoNewline
        Write-Host $policy.context.ToUpper() -ForegroundColor Yellow
        Write-Host "  Persona: " -NoNewline
        Write-Host $policy.persona -ForegroundColor White
        Write-Host ""

        # Tier info
        $tierColor = switch ($policy.tier) {
            'ultra-strict' { 'Red' }
            'moderate-strict' { 'Yellow' }
            'guided' { 'Green' }
            default { 'White' }
        }
        Write-Host "Base Tier: " -NoNewline
        Write-Host $policy.tier.ToUpper() -ForegroundColor $tierColor
        Write-Host ""
        
        # Rules
        Write-Host "Active Rules:" -ForegroundColor Cyan
        Write-Host "  ▶ Min Thoughts: " -NoNewline
        Write-Host $policy.min_thoughts -ForegroundColor Green
        
        Write-Host "  ▶ Research:     " -NoNewline
        if ($policy.require_research) { Write-Host "REQUIRED" -ForegroundColor Red } else { Write-Host "Optional" -ForegroundColor DarkGray }

        Write-Host "  ▶ Lesson Scan:  " -NoNewline
        if ($policy.require_lesson_scan) { Write-Host "REQUIRED" -ForegroundColor Red } else { Write-Host "Optional" -ForegroundColor DarkGray }
        Write-Host ""

        # Forbidden
        if ($policy.forbidden_patterns -and $policy.forbidden_patterns.Count -gt 0) {
            Write-Host "Forbidden Patterns:" -ForegroundColor Red
            foreach ($pat in $policy.forbidden_patterns) {
                Write-Host "  ❌ $pat" -ForegroundColor DarkRed
            }
            Write-Host ""
        }
        
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
    }
    catch {
        Write-Error "Exception during policy retrieval: $_"
    }
}
