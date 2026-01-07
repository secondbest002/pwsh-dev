# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LibrarianBrain.ps1 :: AI Engine (Gemini API Integration)                    ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] GEMINI API CALLER
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-LibrarianAI {
    <#
    .SYNOPSIS
    Send a prompt to the Gemini API and return the response.
    .DESCRIPTION
    Core AI engine for the Librarian. Handles API communication with Gemini.
    .PARAMETER Prompt
    The user's question or prompt.
    .PARAMETER SystemPrompt
    Optional system instruction for the AI.
    .PARAMETER Context
    Optional context from library documentation.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Prompt,
        
        [string]$SystemPrompt,
        [string]$Context
    )
    
    # ─── PRIMARY PATH: GEMINI CLI ────────────────────────────────────────────
    # ─── PRIMARY PATH: GEMINI CLI ────────────────────────────────────────────
    if ($Script:LibrarianConfig.UseCLI -and $Script:LibrarianConfig.CachedGemini) {
        try {
            Write-Verbose "[LibrarianBrain] Attempting CLI execution..."
            # Combine System Prompt + Context into the main prompt for CLI
            # (CLI wrapper handles context injection logic internally if passed, 
            # but for simple single-shot we construct the full text here to be safe)
            
            $FullPrompt = $Prompt
            if ($SystemPrompt) { $FullPrompt = "INSTRUCTION: $SystemPrompt`n`n$FullPrompt" }
            if ($Context) { 
                # Use the CLI wrapper's Context param to handle injection cleanly
            }
            
            return Invoke-GeminiCLI -Prompt $FullPrompt -Context $Context
        }
        catch {
            Write-Warning "[LibrarianBrain] CLI Mode Failed. Falling back to API... ($_)"
            # Fallthrough to REST logic
        }
    }

    # ─── FALLBACK PATH: REST API ─────────────────────────────────────────────
    $APIKey = Get-LibrarianAPIKey
    if (-not $APIKey) {
        throw "API Key not configured. Run: Set-LibrarianAPIKey -APIKey 'your-key'"
    }
    
    $Model = $Script:LibrarianConfig.Model
    $BaseUrl = "https://generativelanguage.googleapis.com/v1beta/models"
    $Endpoint = "$BaseUrl/${Model}:generateContent?key=$APIKey"
    
    # Build system instruction
    $SystemText = if ($SystemPrompt) { $SystemPrompt } else {
        "You are the Librarian, a helpful AI assistant that answers questions about PowerShell modules and code. Be concise and practical."
    }
    
    # Inject context if available
    if ($Context) {
        $SystemText += "`n`nUse the following documentation as context:`n$Context"
    }
    
    # Build request body
    $Body = @{
        system_instruction = @{
            parts = @(@{ text = $SystemText })
        }
        contents           = @(
            @{
                role  = "user"
                parts = @(@{ text = $Prompt })
            }
        )
        generationConfig   = @{
            temperature     = 0.7
            maxOutputTokens = 8192
        }
    }
    
    try {
        $Response = Invoke-RestMethod -Uri $Endpoint -Method Post -Body ($Body | ConvertTo-Json -Depth 10) -ContentType "application/json"
        
        if ($Response.candidates -and $Response.candidates[0].content.parts) {
            return [PSCustomObject]@{
                Text       = $Response.candidates[0].content.parts[0].text
                Model      = $Model
                TokenCount = $Response.usageMetadata.totalTokenCount
            }
        }
        else {
            throw "Unexpected API response format."
        }
    }
    catch {
        throw "Gemini API Error: $_"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] CHAIN OF THOUGHT (CoT) ENGINE
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-LibrarianThinkInternal {
    <#
    .SYNOPSIS
    Execute a Chain-of-Thought reasoning process.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Problem,
        
        [int]$Steps = 3
    )
    
    $ThinkingPrompt = @"
You are a methodical problem solver. Break down this problem into $Steps clear steps.
For each step, show your reasoning before moving to the next.
Finally, provide a concrete solution.

Problem: $Problem
"@
    
    # Context Injection (Automated via LibrarianContext if available)
    $ContextStr = $null
    
    # 1. Project Context (Static Capability)
    if (Get-Command Get-LibrarianProjectContext -ErrorAction SilentlyContinue) {
        $Ctx1 = Get-LibrarianProjectContext
        if ($Ctx1) { $ContextStr += "`n`n$Ctx1" }
    }
    
    # 2. Ghost Context (Dynamic History)
    if (Get-Command Get-LibrarianGhostContext -ErrorAction SilentlyContinue) {
        $Ctx2 = Get-LibrarianGhostContext -Lines 20
        if ($Ctx2) { $ContextStr += "`n`n$Ctx2" }
    }

    $Result = Invoke-LibrarianAI -Prompt $ThinkingPrompt -Context $ContextStr
    return $Result
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] SIMPLE ASK (No Context)
# ─────────────────────────────────────────────────────────────────────────────
function Ask-LibrarianDirect {
    <#
    .SYNOPSIS
    Ask the Librarian a question without library context.
    #>
    # [PSSA Suppression] "Ask" verb is intentional for UX - "Ask the Librarian" is the metaphor
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Question
    )

    
    $ContextStr = $null
    if (Get-Command Get-LibrarianGhostContext -ErrorAction SilentlyContinue) {
        $ContextStr = Get-LibrarianGhostContext -Lines 15
    }

    $Result = Invoke-LibrarianAI -Prompt $Question -Context $ContextStr
    Write-LibrarianResponse -Response $Result.Text -Model $Result.Model -TokenCount $Result.TokenCount
}
