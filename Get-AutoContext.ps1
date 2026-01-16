function Get-AutoContext {
    <#
    .SYNOPSIS
        The Auto-Pilot: Proactive Context Injection.
    .DESCRIPTION
        Analyzes the task description and injects:
        - Relevant Lessons
        - Suggested Workflows
        - Quality Requirements
    .PARAMETER Task
        Description of what you are about to do.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Task
    )

    $cli = "$HOME\Documents\PowerShell\.agent\sdk\agent_cli.py"
    
    try {
        $json = python $cli get-context "$Task"
        $data = $json | ConvertFrom-Json
        
        Write-Host " [?] Auto-Pilot Context:" -ForegroundColor Cyan
        
        if ($data.lessons) {
            Write-Host "  [Recall]" -ForegroundColor Yellow
            foreach ($l in $data.lessons) {
                Write-Host "   - $($l.title)"
            }
        }
        
        if ($data.suggested_workflows) {
            Write-Host "  [Strategy]" -ForegroundColor Yellow
            foreach ($w in $data.suggested_workflows) {
                Write-Host "   - $w"
            }
        }
        
        if ($data.quality_requirements) {
            Write-Host "  [Governance]" -ForegroundColor Yellow
            foreach ($q in $data.quality_requirements) {
                Write-Host "   - $q"
            }
        }
        
        # --- SKILL INJECTION MIDDLEWARE ---
        # Smartly injects mandatory skills based on the task description
        $ValidationResult = $data
        
        if (Get-Command Invoke-SkillInjection -ErrorAction SilentlyContinue) {
            # Convert data to string to allow appending the skill text
            $ContextString = $data | ConvertTo-Json -Depth 5
            $ValidationResult = Invoke-SkillInjection -Context $ContextString -TaskDescription $Task
        }
        
        return $ValidationResult
    }
    catch {
        Write-Warning "Failed to get context: $_"
    }
}
