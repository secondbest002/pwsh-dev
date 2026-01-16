function Update-AgentContext {
    <#
    .SYNOPSIS
        Generates the brain/active_context.md file for Multi-Agent Symbiosis.
    .DESCRIPTION
        Scans the current environment, git status, and recent activity to create a context file
        that other agents (like Gemini CLI) can read to understand the current state.
    #>
    [CmdletBinding()]
    param(
        [string]$Message = "Routine Update"
    )

    $BrainDir = ".agent/brain"
    if (-not (Test-Path $BrainDir)) { New-Item -ItemType Directory -Path $BrainDir -Force | Out-Null }
    
    $ContextFile = Join-Path $BrainDir "active_context.md"

    # Gather Context
    $Date = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $Location = Get-Location
    $GitStatus = git status --short 2>&1 | Out-String
    if (-not $GitStatus) { $GitStatus = "Not a git repo or clean." }
    
    $Process = Get-Process -Name "pwsh", "powershell" -ErrorAction SilentlyContinue | Select-Object -First 1

    # Format Context
    $Content = @"
# 🧠 Living Context: Active Session

**Last Update**: $Date
**Status**: $Message
**Working Directory**: $Location

## 🏗️ Version Control Status
```text
$GitStatus
```

## 🛠️ Environment
- **PowerShell PID**: $($Process.Id)
- **User**: $env:USERNAME

## 📝 Recent Task (from task.md if available)
$(if (Test-Path .agent/task.md) { Get-Content .agent/task.md -Head 5 | Out-String } else { "No task.md found." })

## 🚨 Active Issues / Blockers
(Agent to fill this during debugging)

"@

    Set-Content -Path $ContextFile -Value $Content
    Write-Host "✅ Context updated at $ContextFile" -ForegroundColor Cyan
}

# Export function so it can be used if dot-sourced
Export-ModuleMember -Function Update-AgentContext -ErrorAction SilentlyContinue
