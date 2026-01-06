function Enter-LibrarianTUI {
    <#
    .SYNOPSIS
    Launches the native Gemini CLI TUI, resuming the current Librarian session.
    
    .DESCRIPTION
    "The Bridge". Allows you to jump from a command-line Librarian interaction
    directly into the beautiful, interactive Gemini TUI, carrying over all
    context and memory from your current session.
    
    .EXAMPLE
    lib "What is 2+2?"
    libtui
    # (Opens TUI where the AI remembers you asked about 2+2)
    
    .NOTES
    Requires 'gemini' CLI tool.
    #>
    [CmdletBinding()]
    [Alias("libtui")]
    param(
        [switch]$NewSession
    )
    
    if (-not (Get-Command gemini -ErrorAction SilentlyContinue)) {
        Write-Warning "Gemini CLI not found. TUI mode unavailable."
        return
    }
    
    
    $ArgsList = @()
    
    # Resume Session Logic
    if (-not $NewSession -and $Script:LibrarianSession.ID) {
        $ArgsList += "--resume"
        $ArgsList += $Script:LibrarianSession.ID
        Write-SereneLog -Message "Bridging to TUI Session: $($Script:LibrarianSession.ID)" -Style "success"
    }
    else {
        Write-SereneLog -Message "Starting fresh TUI Session..." -Style "info"
    }
    
    try {
        # Native execution for TUI takeover
        $StartInfo = New-Object System.Diagnostics.ProcessStartInfo
        
        $CommandData = Get-Command gemini -ErrorAction Stop
        $Source = $CommandData.Source
        
        if ($Source -match '\.ps1$') {
            # Handle PowerShell Wrapper (npm global on Windows often uses .ps1)
            $StartInfo.FileName = "pwsh" # or powershell
            # Use -File to execute the script properly
            $StartInfo.Arguments = "-File `"$Source`" " + ($ArgsList -join " ")
        }
        elseif ($Source -match '\.cmd$') {
            # Handle CMD Wrapper
            $StartInfo.FileName = "cmd.exe"
            $StartInfo.Arguments = "/c `"$Source`" " + ($ArgsList -join " ")
        }
        else {
            # Direct Execution
            $StartInfo.FileName = $Source
            $StartInfo.Arguments = $ArgsList -join " "
        }
        
        $StartInfo.UseShellExecute = $false
        
        $Process = [System.Diagnostics.Process]::Start($StartInfo)
        $Process.WaitForExit()
        
        Write-SereneLog -Message "Returned from TUI." -Style "muted"
    }
    catch {
        Write-Error "Failed to launch TUI: $_"
    }
}
