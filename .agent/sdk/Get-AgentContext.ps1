<#
.SYNOPSIS
    Get context-aware governance rules for a task.

.DESCRIPTION
    Invokes the AgentSDK governance-inject command to get context-aware rules
    tailored to the current task type, module, and model. Uses DYNAMIC layer
    of the three-tier governance system.

.PARAMETER TaskType
    Type of task: scaffold, debug, enhance, test, audit, optimize

.PARAMETER Module
    Module name for module-specific rules (e.g., EmptyX.Downloader)

.PARAMETER Model
    Model name for model-specific hints (auto-detected if not provided)

.PARAMETER AsObject
    Return as PSCustomObject instead of formatted text

.EXAMPLE
    Get-AgentContext -TaskType scaffold -Module EmptyX.Downloader
    Returns governance rules for scaffolding in the Downloader module.

.EXAMPLE
    Get-AgentContext -TaskType debug -Model gemini-3-flash -AsObject
    Returns governance rules as a PowerShell object.
#>
function Get-AgentContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Query,

        [Parameter()]
        [switch]$AsObject
    )

    $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
    $args = @('get-context', '--query', $Query)

    try {
        # Execute Python SDK
        $result = python $sdkPath @args 2>&1

        if ($LASTEXITCODE -ne 0) {
            Write-Error "Failed to get context: $result"
            return
        }

        # Parse JSON result
        $json = $result | ConvertFrom-Json

        if (-not $json.success) {
            Write-Error "Context retrieval failed: $($json.error)"
            return
        }

        if ($AsObject) {
            return $json
        }

        # Format output
        Write-Host ""
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host " THE SUBCONSCIOUS 🧠" -ForegroundColor Cyan
        Write-Host " Context for: '$Query'" -ForegroundColor Yellow
        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
        Write-Host ""
        
        # 1. Relevant Lessons
        if ($json.lessons -and $json.lessons.Count -gt 0) {
            Write-Host "📚 Relevant Lessons:" -ForegroundColor Green
            foreach ($lesson in $json.lessons) {
                $sim = if ($lesson.similarity) { " ($([math]::Round($lesson.similarity * 100))%)" } else { "" }
                Write-Host "   • $($lesson.title)$sim" -ForegroundColor White
                Write-Host "     File: $($lesson.filename)" -ForegroundColor DarkGray
                if ($lesson.tags) {
                    Write-Host "     Tags: $($lesson.tags -join ', ')" -ForegroundColor DarkGray
                }
                Write-Host ""
            }
        }
        else {
            Write-Host "📚 No specific lessons found." -ForegroundColor DarkGray
            Write-Host ""
        }

        # 2. Suggested Workflows
        if ($json.suggested_workflows -and $json.suggested_workflows.Count -gt 0) {
            Write-Host "⚡ Suggested Workflows:" -ForegroundColor Cyan
            foreach ($wf in $json.suggested_workflows) {
                Write-Host "   → $wf" -ForegroundColor White
            }
            Write-Host ""
        }

        # 3. Quality Requirements
        if ($json.quality_requirements -and $json.quality_requirements.Count -gt 0) {
            Write-Host "🛡️ Quality Requirements:" -ForegroundColor Yellow
            foreach ($req in $json.quality_requirements) {
                Write-Host "   ⚠ $req" -ForegroundColor DarkYellow
            }
            Write-Host ""
        }

        # 4. Recent History (if module context)
        if ($json.recent_sessions -and $json.recent_sessions.Count -gt 0) {
            Write-Host "📜 Recent Session History:" -ForegroundColor Magenta
            foreach ($sess in $json.recent_sessions) {
                Write-Host "   [$($sess.date)] $($sess.session_id)" -ForegroundColor White
                Write-Host "   $($sess.notes_snippet)..." -ForegroundColor DarkGray
                Write-Host ""
            }
        }

        Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor DarkGray
    }
    catch {
        Write-Error "Exception during context retrieval: $_"
    }
}

