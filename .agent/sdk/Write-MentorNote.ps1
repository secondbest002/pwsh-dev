function Write-MentorNote {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,

        [Parameter()]
        [ValidateSet('Tip', 'Warning', 'Insight', 'Philosophy')]
        [string]$Type = 'Insight'
    )

    $icon = switch ($Type) {
        'Tip' { '💡' }
        'Warning' { '⚠' }
        'Insight' { '🧠' }
        'Philosophy' { '🧘' }
    }

    $color = switch ($Type) {
        'Tip' { 'Green' }
        'Warning' { 'Red' }
        'Insight' { 'Cyan' }
        'Philosophy' { 'Magenta' }
    }

    Write-Host ""
    Write-Host " $icon MENTOR NOTE ($Type)" -ForegroundColor $color
    Write-Host " ──────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    
    # Wrap text manually if needed, or just display
    # Simple line splitting for now to avoid huge blocks
    $lines = $Message -split "`n"
    foreach ($line in $lines) {
        Write-Host " $line" -ForegroundColor White
    }
    
    Write-Host " ──────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    Write-Host ""
}
