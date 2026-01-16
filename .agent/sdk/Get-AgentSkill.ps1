function Get-AgentSkill {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Query
    )

    process {
        Write-SereneLog "Analyzing skills for: $Query"
        
        # Load skills manifest from filesystem
        $skillFiles = Get-ChildItem "$PSScriptRoot\..\skills" -Recurse -Filter "SKILL.md"
        
        # Simple keywords for now - Cortex upgrade will add embedding search later
        # Logic: Check if description or name matches the query keywords
        
        $bestMatch = $null
        
        foreach ($file in $skillFiles) {
            $name = $null
            $desc = $null
            
            $content = Get-Content $file.FullName -Raw
            # Parse Frontmatter (simple)
            if ($content -match "name: (.+)") { $name = $matches[1].Trim() }
            if ($content -match "description: (.+)") { $desc = $matches[1].Trim() }
            
            $isMatch = $false
            
            # Simple keyword matching
            if ($Query -match "debug" -and $name -match "debugging") { $isMatch = $true }
            if ($Query -match "test" -and $name -match "test-driven") { $isMatch = $true }
            if ($Query -match "powershell" -and $name -match "powershell") { $isMatch = $true }
            if ($Query -match "kaizen" -and $name -match "kaizen") { $isMatch = $true }
            
            # New Skills (Security)
            if ($Query -match "security|audit|scan|hack" -and $name -match "ethical-hacking|pentest") { $isMatch = $true }
            
            # New Skills (Architecture)
            if ($Query -match "architect|design pattern" -and $name -match "architecture|architect") { $isMatch = $true }
            
            # New Skills (UI/Design)
            if ($Query -match "ui|dashboard|tui|design" -and $name -match "serene-ui") { $isMatch = $true }
            
            # New Skills (Docs)
            if ($Query -match "doc|write|changelog" -and $name -match "doc-|comms") { $isMatch = $true }
            
            # Brainstormed Skills (Next-Gen)
            if ($Query -match "fix|heal|refine|auto-fix" -and $name -match "autonomous-refine") { $isMatch = $true }
            if ($Query -match "threat|risk|stride|secure design" -and $name -match "threat-modeling") { $isMatch = $true }
            if ($Query -match "review|critique|audit code" -and $name -match "deep-code-review") { $isMatch = $true }
            
            if ($isMatch) {
                # Store the match immediately to avoid loop pollution
                $bestMatch = [PSCustomObject]@{
                    Name        = $name
                    Path        = $file.FullName
                    Description = $desc
                }
            }
        }
        
        if ($bestMatch) {
            return $bestMatch
        }
        
        return $null
    }
}
