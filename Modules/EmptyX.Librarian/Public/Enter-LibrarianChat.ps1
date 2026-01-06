# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Enter-LibrarianChat.ps1 :: Interactive Chat Mode                            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Enter-LibrarianChat {
    <#
    .SYNOPSIS
    Enter an interactive chat session with the Librarian.
    
    .DESCRIPTION
    Opens a chat loop where you can ask questions interactively.
    The Librarian uses your library index for context-aware answers.
    
    .PARAMETER NoContext
    Disable library context injection (pure AI chat).
    
    .EXAMPLE
    Enter-LibrarianChat
    
    .EXAMPLE
    Enter-LibrarianChat -NoContext
    #>
    [CmdletBinding()]
    param(
        [switch]$NoContext
    )
    
    # Check API key
    $APIKey = Get-LibrarianAPIKey
    if (-not $APIKey) {
        Write-SereneLog -Message "API Key not configured. Run: Set-LibrarianAPIKey -APIKey 'your-key'" -Style "error"
        return
    }
    
    # Display banner
    $Banner = @(
        ""
        "  Welcome to the Librarian Chat"
        "  Type your questions, or use these commands:"
        ""
        "  /help     - Show available commands"
        "  /status   - Show current status"
        "  /clear    - Clear conversation"
        "  /exit     - Exit chat"
        ""
    )
    Write-SereneBox -Title "$($Script:LibIcons.Chat) Librarian Chat" -Content $Banner -Style "primary"
    
    # Chat history for context
    $History = [System.Collections.Generic.List[object]]::new()
    
    # Chat loop
    while ($true) {
        Write-Host ""
        $PromptIcon = "$([char]0x1b)[36m  $($Script:LibIcons.Book) $([char]0x1b)[0m"
        $UserInput = Read-Host "${PromptIcon}You"
        
        if ([string]::IsNullOrWhiteSpace($UserInput)) { continue }
        
        # Handle commands
        switch -Regex ($UserInput.Trim().ToLower()) {
            '^/exit$|^/quit$|^/q$' {
                Write-SereneLog -Message "Goodbye!" -Style "info" -Icon $Script:LibIcons.Book
                return
            }
            '^/help$|^/\?$' {
                $HelpContent = @(
                    ""
                    "  /help     - Show this help"
                    "  /status   - Show Librarian status"
                    "  /clear    - Clear conversation history"
                    "  /context  - Toggle library context (currently: $(-not $NoContext))"
                    "  /exit     - Exit chat"
                    ""
                )
                Write-SereneBox -Title "Commands" -Content $HelpContent -Style "secondary"
                continue
            }
            '^/status$' {
                Get-LibrarianStatus
                continue
            }
            '^/clear$' {
                $History.Clear()
                Write-SereneLog -Message "Conversation cleared." -Style "success" -Icon $Script:LibIcons.Success
                continue
            }
            '^/context$' {
                $NoContext = -not $NoContext
                $Status = if ($NoContext) { "OFF" } else { "ON" }
                Write-SereneLog -Message "Library context: $Status" -Style "info" -Icon $Script:LibIcons.Info
                continue
            }
        }
        
        # Build context if enabled
        $Context = $null
        if (-not $NoContext) {
            $FoundItems = Find-LibraryMatch -Query $UserInput -MaxResults 2
            if ($FoundItems.Count -gt 0) {
                $Context = Build-LibrarianContext -MatchResults $FoundItems
            }
        }
        
        # Call AI
        try {
            Write-SereneLog -Message "Thinking..." -Style "info" -Icon $Script:LibIcons.Think
            $Result = Invoke-LibrarianAI -Prompt $UserInput -Context $Context
            Write-LibrarianResponse -Response $Result.Text -Model $Result.Model -TokenCount $Result.TokenCount
            
            # Add to history
            $History.Add(@{ Role = "user"; Content = $UserInput })
            $History.Add(@{ Role = "assistant"; Content = $Result.Text })
        }
        catch {
            Write-SereneLog -Message "Error: $_" -Style "error" -Icon $Script:LibIcons.Error
        }
    }
}
