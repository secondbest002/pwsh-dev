<#
.SYNOPSIS
    Get governance policy for a model.

.DESCRIPTION
    Retrieves the governance policy configuration for a specific model
    from model-policies.json. Shows strictness tier, mandatory tools,
    validators, and behavioral notes.

.PARAMETER Model
    Model name (auto-detected if not provided)

.PARAMETER AsObject
    Return as PSCustomObject instead of formatted output

.EXAMPLE
    Get-AgentPolicy -Model gemini-3-flash
    Shows governance policy for Gemini Flash.

.EXAMPLE
    Get-AgentPolicy
    Shows policy for the current session's model.
#>
function Get-AgentPolicy {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Model,

        [Parameter()]
        [switch]$AsObject
    )

    $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
    $args = @('governance-policy')

    if ($Model) {
        $args += @('--model', $Model)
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
            return $json
        }

        # Format output
        $policy = $json.policy
        
        Write-Host ""
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host " GOVERNANCE POLICY: $($policy.display_name)" -ForegroundColor Cyan
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host ""
        
        # Tier info
        $tierColor = switch ($policy.strictness_tier) {
            'ultra-strict' { 'Red' }
            'moderate-strict' { 'Yellow' }
            'guided' { 'Green' }
            default { 'White' }
        }
        Write-Host "Strictness Tier: " -NoNewline
        Write-Host $policy.strictness_tier.ToUpper() -ForegroundColor $tierColor
        
        Write-Host "Enforcement Level: $($policy.enforcement_level)"
        Write-Host ""
        
        # Mandatory tools
        if ($policy.mandatory_tools) {
            Write-Host "Mandatory Tools:" -ForegroundColor Cyan
            
            if ($policy.mandatory_tools.'sequential-thinking') {
                $st = $policy.mandatory_tools.'sequential-thinking'
                if ($st.enabled) {
                    Write-Host "  ▶ sequential-thinking" -ForegroundColor Green
                    Write-Host "    Min thoughts: architecture=$($st.min_thoughts.architecture), debugging=$($st.min_thoughts.debugging), simple=$($st.min_thoughts.simple)" -ForegroundColor DarkGray
                }
            }
            
            if ($policy.mandatory_tools.'perplexity-ask') {
                $pa = $policy.mandatory_tools.'perplexity-ask'
                if ($pa.enabled) {
                    Write-Host "  ▶ perplexity-ask" -ForegroundColor Green
                    Write-Host "    Required for: $($pa.required_for -join ', ')" -ForegroundColor DarkGray
                }
            }
            Write-Host ""
        }
        
        # Validators
        if ($policy.validators) {
            Write-Host "Validators:" -ForegroundColor Cyan
            Write-Host "  Mandatory: $($policy.validators.mandatory -join ', ')" -ForegroundColor Green
            if ($policy.validators.recommended) {
                Write-Host "  Recommended: $($policy.validators.recommended -join ', ')" -ForegroundColor Yellow
            }
            Write-Host ""
        }
        
        # Auto-retry
        if ($policy.auto_retry) {
            $ar = $policy.auto_retry
            Write-Host "Auto-Retry: " -NoNewline
            if ($ar.enabled) {
                Write-Host "Enabled (max $($ar.max_attempts) attempts)" -ForegroundColor Green
            }
            else {
                Write-Host "Disabled" -ForegroundColor Red
            }
            Write-Host ""
        }
        
        # Behavioral notes
        if ($policy.behavioral_notes -and $policy.behavioral_notes.Count -gt 0) {
            Write-Host "Behavioral Notes:" -ForegroundColor Yellow
            foreach ($note in $policy.behavioral_notes) {
                Write-Host "  ⚠ $note" -ForegroundColor DarkYellow
            }
            Write-Host ""
        }
        
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
    }
    catch {
        Write-Error "Exception during policy retrieval: $_"
    }
}

