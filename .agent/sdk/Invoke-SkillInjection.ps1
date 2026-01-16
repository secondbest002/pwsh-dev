function Invoke-SkillInjection {
    [CmdletBinding()]
    param(
        [string]$Context,
        [string]$TaskDescription
    )

    process {
        Write-SereneLog "Checking for relevant skills..."
        
        # Call the Smart Probe
        $skill = Get-AgentSkill -Query $TaskDescription
        
        if ($skill) {
            Write-SereneLog "Injecting Skill: $($skill.Name)"
            $content = Get-Content $skill.Path -Raw
            
            $injection = "
<SKILL_INJECTION name='$($skill.Name)'>
$content
</SKILL_INJECTION>
"
            return "$Context`n$injection"
        }
        
        return $Context
    }
}
