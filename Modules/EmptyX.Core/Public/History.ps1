# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  History.ps1 :: Module History & Scorecard Reader                            ║
# ║  Renders archived .md.resolved files with premium EXVS visuals.              ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Show-EXHistory {
    <#
    .SYNOPSIS
    Display the latest scorecard, changelog, or brainstorm session from module history.
    
    .DESCRIPTION
    Searches the Docs/History directory for the most recent .md.resolved file of the 
    specified type and renders it using the EXVS premium panel.
    
    .PARAMETER Type
    The type of history to view: Scorecard, Changelog, or Brainstorm.
    
    .EXAMPLE
    Show-EXHistory -Type Scorecard
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("Scorecard", "Changelog", "Brainstorm")]
        [string]$Type = "Scorecard"
    )
    
    # Resolve History directory (assuming execution from Public folder via module load)
    $HistoryDir = Join-Path $PSScriptRoot "../Docs/History"
    
    if (-not (Test-Path $HistoryDir)) {
        Write-Warning "History directory not found at: $HistoryDir"
        return
    }
    
    $LatestFile = Get-ChildItem -Path $HistoryDir -Filter "*$($Type)*.md.resolved" | 
                  Sort-Object LastWriteTime -Descending | 
                  Select-Object -First 1
    
    if ($null -eq $LatestFile) {
        Write-Warning "No recent $($Type) found in history."
        return
    }
    
    try {
        $Content = Get-Content $LatestFile.FullName -Raw
        
        # Use EXVS if available, else fallback to raw output
        if (Get-Command Invoke-EXVS -ErrorAction SilentlyContinue) {
            $Payload = @{ 
                title    = "$($Type): $($LatestFile.BaseName -replace '\.md\.resolved', '')"
                markdown = $true 
                content  = $Content
                expand   = $true
                style    = "accent"
            }
            Invoke-EXVS -Mode panel -Payload $Payload
        }
        else {
            Write-Host "`n=== $($Type): $($LatestFile.Name) ===`n" -ForegroundColor Cyan
            Write-Host $Content
        }
    }
    catch {
        Write-Error "Failed to read history file: $_"
    }
}
