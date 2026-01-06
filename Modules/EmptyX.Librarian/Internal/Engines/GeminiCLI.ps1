# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  GeminiCLI.ps1 :: Local CLI Wrapper for Librarian                            ║
# ║  [UPDATED: 2026-01-06] Fixed deprecated -p and --output-format flags         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# State Variable for Session Persistance
if (-not $Script:LibrarianSession) {
    $Script:LibrarianSession = @{
        ID        = $null
        LastQuery = ""
    }
}

function Invoke-GeminiCLI {
    <#
    .SYNOPSIS
    Wraps the local 'gemini' CLI tool for high-performance AI queries.
    
    .DESCRIPTION
    Executes the Google Gemini CLI and captures text responses.
    Uses stdin for prompt input to handle long queries safely.
    
    .PARAMETER Prompt
    The user query.
    
    .PARAMETER SessionId
    Optional session ID to resume conversation.
    
    .PARAMETER Context
    Optional context string to prepend.
    
    .OUTPUTS
    [PSCustomObject] @{ Text = "..."; Model = "Gemini CLI" }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Prompt,
        
        [string]$SessionId,
        [string]$Context
    )
    
    # 0. Check Requirement
    if (-not (Get-Command gemini -ErrorAction SilentlyContinue)) {
        throw "Gemini CLI not found. Install it or use API Key mode."
    }
    
    # 1. Build Command Arguments
    # [FIX 2026-01-06] Removed deprecated -p and --output-format json flags
    # The modern CLI uses positional arguments and stdin for prompts
    $ArgsList = [System.Collections.Generic.List[string]]::new()
    
    # Session Management (Memory) - --resume still works
    $UseSession = if ($SessionId) { $SessionId } else { $Script:LibrarianSession.ID }
    
    if ($UseSession) {
        $ArgsList.Add("--resume")
        $ArgsList.Add($UseSession)
        Write-Verbose "[GeminiCLI] Resuming Session: $UseSession"
    }

    # Context Injection (Prepend to prompt)
    $FinalPrompt = $Prompt
    if ($Context -and -not $UseSession) {
        $FinalPrompt = "CONTEXT:`n$Context`n`nQUERY:`n$Prompt"
        Write-Verbose "[GeminiCLI] Injected Context into new session."
    }
    
    # 2. Execute
    Write-Verbose "[GeminiCLI] Executing: gemini $($ArgsList -join ' ') (stdin: prompt)"
    try {
        $ProcessInfo = New-Object System.Diagnostics.ProcessStartInfo
        
        # Resolve Command Source
        $CommandData = Get-Command gemini -ErrorAction Stop
        $Source = $CommandData.Source
        
        if ($Source -match '\.ps1$') {
            # Handle PowerShell Wrapper (npm global on Windows often uses .ps1)
            $ProcessInfo.FileName = "pwsh"
            $ProcessInfo.Arguments = "-File `"$Source`" " + ($ArgsList -join " ")
        }
        elseif ($Source -match '\.cmd$') {
            $ProcessInfo.FileName = "cmd.exe"
            $ProcessInfo.Arguments = "/c `"$Source`" " + ($ArgsList -join " ")
        }
        else {
            $ProcessInfo.FileName = $Source
            $ProcessInfo.Arguments = $ArgsList -join " "
        }

        $ProcessInfo.RedirectStandardOutput = $true
        $ProcessInfo.RedirectStandardError = $true
        $ProcessInfo.RedirectStandardInput = $true
        $ProcessInfo.UseShellExecute = $false
        $ProcessInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        
        $Process = [System.Diagnostics.Process]::Start($ProcessInfo)
        
        # Write Prompt to Stdin (handles long prompts safely)
        $Process.StandardInput.WriteLine($FinalPrompt)
        $Process.StandardInput.Close()
        
        $RawOutput = $Process.StandardOutput.ReadToEnd()
        $RawError = $Process.StandardError.ReadToEnd()
        $Process.WaitForExit()
        
        if ($Process.ExitCode -ne 0) {
            throw "CLI Exited with code $($Process.ExitCode): $RawError"
        }
        
        # 3. Parse Output (Plain text, not JSON)
        # Trim whitespace and return
        $ResponseText = $RawOutput.Trim()
        
        if ([string]::IsNullOrWhiteSpace($ResponseText)) {
            throw "CLI returned empty response. Stderr: $RawError"
        }
        
        # 4. Update Internal Session State
        # Note: New CLI doesn't return session_id in output, 
        # so we rely on --resume with "latest" or explicit tracking
        $Script:LibrarianSession.LastQuery = $Prompt
        
        return [PSCustomObject]@{
            Text       = $ResponseText
            SessionId  = $UseSession
            Model      = "Gemini CLI"
            TokenCount = $null  # Not available in CLI mode
        }
    }
    catch {
        Write-Error "[GeminiCLI] Execution Failed: $_"
        throw $_
    }
}
