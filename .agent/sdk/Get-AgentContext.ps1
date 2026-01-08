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
        [Parameter(Mandatory = $true)]
        [ValidateSet('scaffold', 'debug', 'enhance', 'test', 'audit', 'optimize')]
        [string]$TaskType,

        [Parameter()]
        [string]$Module,

        [Parameter()]
        [string]$Model,

        [Parameter()]
        [switch]$AsObject
    )

    # Build Python command
    $sdkPath = Join-Path $PSScriptRoot 'AgentSDK.py'
    $args = @('governance-inject', '--task-type', $TaskType)

    if ($Module) {
        $args += @('--module', $Module)
    }

    if ($Model) {
        $args += @('--model', $Model)
    }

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
            Write-Error "Context injection failed: $($json.error)"
            return
        }

        if ($AsObject) {
            return $json
        }

        # Format output
        Write-Host ""
        Write-Host "Task Type: $($json.task_type)" -ForegroundColor Cyan
        Write-Host "Module: $(if ($json.module) { $json.module } else { 'None' })" -ForegroundColor Cyan
        Write-Host "Model: $($json.model)" -ForegroundColor Cyan
        Write-Host "Rules: $($json.rule_count)" -ForegroundColor Green
        Write-Host ""
        Write-Host $json.context -ForegroundColor Yellow
    }
    catch {
        Write-Error "Exception during context injection: $_"
    }
}

