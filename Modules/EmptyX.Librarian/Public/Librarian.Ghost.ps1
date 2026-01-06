function Enable-LibrarianGhost {
    <#
    .SYNOPSIS
    Activates the Invisible Librarian (Ghost Mode) for this session.
    
    .DESCRIPTION
    Registers a PSReadLine handler that silently captures interesting CLI commands
    and saves them to a local JSONL file for future AI indexing.
    
    Features:
    - Non-blocking (async-like behavior)
    - Auto-redaction of secrets
    - Noise filtering
    
    .EXAMPLE
    Enable-LibrarianGhost
    #>
    [CmdletBinding()]
    param()

    # Verify Internal Module Logic exists
    if (-not (Get-Command Write-GhostBuffer -ErrorAction SilentlyContinue)) {
        Write-Error "[EmptyX.Librarian] Ghost Engine not loaded. Internal error."
        return
    }

    try {
        # Create the robust handler that references the internal function
        # We use a closure or direct reference. 
        # Note: PSReadLine handlers run in a slightly different scope, so we need to be careful.
        # The cleanest way is to calls the globally exported/module-exported internal function.
        
        $Handler = {
            param($line)
            # Invoke the internal function from the module
            Write-GhostBuffer -Command $line -Context "Interactive"
        }

        Set-PSReadLineOption -AddToHistoryHandler $Handler -ErrorAction Stop
        
        Write-SereneStatus -Message "Invisible Librarian (Ghost Mode)" -Status "success" -Detail "Activated"
        Write-SereneLog -Message "Commands will be captured to ~/.emptyx/librarian/ghost_buffer.jsonl" -Style "Muted"
    }
    catch {
        Write-Error "Failed to enable Ghost Mode: $_"
    }
}

function Disable-LibrarianGhost {
    <#
    .SYNOPSIS
    Deactivates the Invisible Librarian.
    #>
    [CmdletBinding()]
    param()

    try {
        # Reset handler to $null (or default behavior)
        # Note: This clears ALL history handlers. If user has others, this might be annoying.
        # For now, we assume we own this slot.
        Set-PSReadLineOption -AddToHistoryHandler $null
        
        Write-SereneStatus -Message "Invisible Librarian (Ghost Mode)" -Status "warning" -Detail "Deactivated"
    }
    catch {
        Write-Error "Failed to disable Ghost Mode: $_"
    }
}

function Get-LibrarianRecent {
    <#
    .SYNOPSIS
    Views the recent captured history from the Ghost Buffer.
    
    .PARAMETER Count
    Number of lines to return. Default 10.
    #>
    [CmdletBinding()]
    param(
        [int]$Count = 10
    )

    $BufferPath = $Script:GhostBufferPath
    
    if (-not (Test-Path $BufferPath)) {
        Write-SereneLog -Message "Ghost Buffer is empty." -Style "Warning"
        return
    }

    $Lines = Get-Content -Path $BufferPath -Tail $Count
    
    $Data = @()
    foreach ($L in $Lines) {
        try {
            $Obj = $L | ConvertFrom-Json
            $Data += $Obj
        }
        catch {}
    }

    # Render as Table using EXVS
    if ($Data.Count -gt 0) {
        
        # Prepare data for EXVS table
        $TableData = $Data | Select-Object @{N = "Time"; E = { $_.timestamp } }, @{N = "Command"; E = { $_.command } }
        
        Invoke-EXVS -Mode table -Payload @{
            title = "Ghost Buffer (Recent)"
            rows  = $TableData
        }
    }
}

function Clear-LibrarianMemory {
    <#
    .SYNOPSIS
    Wipes the Ghost Buffer file.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $BufferPath = $Script:GhostBufferPath

    if ($PSCmdlet.ShouldProcess($BufferPath, "Clear Ghost Buffer")) {
        if (Test-Path $BufferPath) {
            Clear-Content $BufferPath -Force
            Write-SereneStatus -Message "Ghost Memory Cleared" -Status "success"
        }
    }
}
