function Get-LessonContext {
    <#
    .SYNOPSIS
        The Recall: Semantic Search for Agent Lessons.
    .DESCRIPTION
        Uses Vector/TF-IDF search to find relevant lessons for a query.
    .PARAMETER Query
        The search string (e.g., "how to fix scope error").
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Query
    )

    $cli = "$HOME\Documents\PowerShell\.agent\sdk\agent_cli.py"
    
    try {
        $json = python $cli search-lessons "$Query"
        $data = $json | ConvertFrom-Json
        
        if ($data.results) {
            Write-Host " [?] Relevant Wisdom Found:" -ForegroundColor Cyan
            foreach ($item in $data.results) {
                Write-Host "  $($item.similarity.ToString('P0')) - $($item.title) ($($item.id))" -ForegroundColor Green
            }
            return $data.results
        }
        else {
            Write-Host "No relevant lessons found." -ForegroundColor Gray
        }
    }
    catch {
        Write-Warning "Failed to search lessons: $_"
    }
}
