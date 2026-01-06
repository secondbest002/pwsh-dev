# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Librarian :: Ghost Engine (Internal)                                 ║
# ║  Handles silent background logging, redaction, and buffering.                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [1] CONFIGURATION
# ------------------------------------------------------------------------------
$Script:GhostBufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
$Script:GhostParentDir = Split-Path $Script:GhostBufferPath -Parent
# [OPTIMIZATION] Memory Buffer to reduce disk IO
$Script:GhostMemBuffer = [System.Collections.Generic.List[string]]::new()
$Script:GhostBufferLimit = 5

# Ensure directory exists
if (-not (Test-Path $Script:GhostParentDir)) {
    New-Item -Path $Script:GhostParentDir -ItemType Directory -Force | Out-Null
}

# [2] REDACTION LOGIC (SAFETY FIRST)
# ------------------------------------------------------------------------------
function Invoke-GhostRedaction {
    <#
    .SYNOPSIS
    Sanitizes input string to remove common secrets.
    #>
    param([string]$InputString)

    if ([string]::IsNullOrWhiteSpace($InputString)) { return "" }

    $Redacted = $InputString

    # Define secret patterns
    $Patterns = @(
        @{ Name = "Bearer Token"; Regex = "Bearer\s+[a-zA-Z0-9\._-]+" }
        @{ Name = "GitHub PAT"; Regex = "ghp_[a-zA-Z0-9]+" }
        @{ Name = "Private Key"; Regex = "-----BEGIN [A-Z ]+ PRIVATE KEY-----" }
        @{ Name = "AWS Key"; Regex = "AKIA[0-9A-Z]{16}" }
        @{ Name = "Password Param"; Regex = "(-p|--password|--secret)\s+[^\s]+" }
    )

    foreach ($P in $Patterns) {
        $Redacted = $Redacted -replace $P.Regex, "<REDACTED:$($P.Name)>"
    }

    return $Redacted
}

# [3] BUFFER LOGIC (STORAGE)
# ------------------------------------------------------------------------------
function Write-GhostBuffer {
    <#
    .SYNOPSIS
    Appends a sanitized entry to the JSONL buffer.
    #>
    param(
        [string]$Command,
        [string]$Context = "Terminal"
    )

    # 1. Filter Noise (Short commands, clear, simple navigation)
    if ($Command.Length -lt 3) { return }
    if ($Command -match "^(clear|cls|cd|ls|dir|pwd|whoami)$") { return }

    # 2. Redact
    $SafeCommand = Invoke-GhostRedaction -InputString $Command

    # 3. Construct Payload
    $Payload = @{
        timestamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss")
        context   = $Context
        command   = $SafeCommand
        session   = $PID
    }

    # 4. Buffer & Flush (Optimization)
    try {
        $JsonLine = $Payload | ConvertTo-Json -Compress -Depth 1
        $Script:GhostMemBuffer.Add($JsonLine)

        if ($Script:GhostMemBuffer.Count -ge $Script:GhostBufferLimit) {
            # Bulk Write
            [System.IO.File]::AppendAllLines($Script:GhostBufferPath, $Script:GhostMemBuffer)
            $Script:GhostMemBuffer.Clear()
        }
    }
    catch {
        # [PSSA Suppression] Intentional silent fail - Ghost must never crash or show errors
        # This is by design: the "Ghost" metaphor means invisible/non-intrusive
    }
}

# [4] HANDLER REGISTRATION
# ------------------------------------------------------------------------------
function Register-GhostHandler {
    # This scriptblock is what runs every time history is added
    $Handler = [ScriptBlock]::Create(@"
        param(`$Command)
        # Import the module function into current scope or call it directly if exported
        # Since this runs in the module scope if registered correctly:
        Write-GhostBuffer -Command `$Command
"@)
    
    # We return the scriptblock. The Public cmdlet will pass this to Set-PSReadLineOption
    return $Handler
}
