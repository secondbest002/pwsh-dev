# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Write-EXLog :: Centralized Logging Primitive                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Script-scope state for log file path
$Script:EXLogFile = $null

function Write-EXLog {
    <#
    .SYNOPSIS
    Centralized logging function for all EmptyX modules.
    .DESCRIPTION
    Writes structured log messages to console and optionally to a file.
    Supports severity levels: Debug, Info, Warn, Error, Fatal.
    .PARAMETER Message
    The log message content.
    .PARAMETER Level
    Severity level: Debug, Info, Warn, Error, Fatal. Default is Info.
    .PARAMETER Source
    The source module or function name for traceability.
    .PARAMETER NoConsole
    If set, suppresses console output (file-only mode).
    .EXAMPLE
    Write-EXLog -Message "Download started" -Level Info -Source "EmptyX.Media"
    .EXAMPLE
    Write-EXLog -Message "API limit reached" -Level Warn -Source "EmptyX.AI"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,

        [Parameter(Position = 1)]
        [ValidateSet("Debug", "Info", "Warn", "Error", "Fatal")]
        [string]$Level = "Info",

        [Parameter()]
        [string]$Source = "EmptyX",

        [Parameter()]
        [switch]$NoConsole
    )

    # Timestamp
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"

    # Color mapping for console output
    $ColorMap = @{
        Debug = "DarkGray"
        Info  = "Cyan"
        Warn  = "Yellow"
        Error = "Red"
        Fatal = "Magenta"
    }

    # Icon mapping for visual clarity
    # Icon mapping for visual clarity
    $IconFunction = Get-Command "Get-EXGlyph" -ErrorAction SilentlyContinue
    $IconMap = @{
        Debug = if ($IconFunction) { Get-EXGlyph "Search" } else { "[?]" }
        Info  = if ($IconFunction) { Get-EXGlyph "Info" } else { "[i]" }
        Warn  = if ($IconFunction) { Get-EXGlyph "Warning" } else { "[!]" }
        Error = if ($IconFunction) { Get-EXGlyph "Error" } else { "[x]" }
        Fatal = if ($IconFunction) { Get-EXGlyph "Health" } else { "[X]" }
    }

    # Format: [TIMESTAMP] [LEVEL] [SOURCE] Message
    $FormattedMessage = "[$Timestamp] [$($Level.ToUpper().PadRight(5))] [$Source] $Message"

    # Console Output (unless suppressed)
    if (-not $NoConsole) {
        if (Get-Command "Write-SereneLog" -ErrorAction SilentlyContinue) {
            # Map levels to Serene Styles
            $StyleMap = @{
                Debug = "Muted"
                Info  = "Info"
                Warn  = "Warning"
                Error = "Error"
                Fatal = "Error"
            }
            # Pass source if SereneLog supports it (it usually doesn't, so append to message or ignore)
            # Better to keep the formatting of EXLog but print with SereneLog?
            # Or trust SereneLog's beauty.
            # Let's format it ourselves or let SereneLog handle it.
            # Start-EmptyXChat uses SereneLog for UI. EXLog is for logs.
            # If I use SereneLog, I get the nice boxy look if configured.
             
            # Compromise: Use SereneLog for the color/icon handling.
            Write-SereneLog -Message $Message -Style $StyleMap[$Level]
        }
        else {
            $Icon = $IconMap[$Level]
            $Color = $ColorMap[$Level]
            Write-Host "$Icon $FormattedMessage" -ForegroundColor $Color
        }
    }

    # File Output (if log file is configured)
    if ($Script:EXLogFile) {
        try {
            Add-Content -Path $Script:EXLogFile -Value $FormattedMessage -ErrorAction SilentlyContinue
        }
        catch {
            # Silent fail for file logging - don't break the app
        }
    }
}

function Set-EXLogFile {
    <#
    .SYNOPSIS
    Configure the log file path for Write-EXLog.
    .DESCRIPTION
    Sets the file path where logs will be written. Creates the file if it doesn't exist.
    .PARAMETER Path
    Absolute path to the log file.
    .PARAMETER Rotate
    If set, rotates the log file if it exceeds 5MB.
    .EXAMPLE
    Set-EXLogFile -Path "$HOME\.emptyx\logs\emptyx.log" -Rotate
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [switch]$Rotate
    )

    $fallbackRoot = if (Get-Command Get-EXDataRoot -ErrorAction SilentlyContinue) {
        Get-EXDataRoot
    }
    else {
        Join-Path $HOME '.config\emptyx'
    }
    $fallbackPath = Join-Path $fallbackRoot 'logs\emptyx.log'

    $candidates = @($Path)
    if ($Path -ne $fallbackPath) {
        $candidates += $fallbackPath
    }

    $initializedPath = $null
    $lastError = $null

    foreach ($candidate in $candidates) {
        try {
            $Dir = Split-Path $candidate -Parent
            if ($Dir -and -not (Test-Path -LiteralPath $Dir)) {
                New-Item -ItemType Directory -Path $Dir -Force -ErrorAction Stop | Out-Null
            }

            # Rotation check (5MB max)
            if ($Rotate -and (Test-Path -LiteralPath $candidate)) {
                $FileInfo = Get-Item -LiteralPath $candidate -ErrorAction Stop
                if ($FileInfo.Length -gt 5MB) {
                    $RotatedName = "$candidate.$(Get-Date -Format 'yyyyMMdd-HHmmss').bak"
                    Move-Item -LiteralPath $candidate -Destination $RotatedName -Force -ErrorAction Stop
                    if (Get-Command Write-SereneLog -ErrorAction SilentlyContinue) {
                        Write-SereneLog -Message "Log rotated to: $RotatedName" -Icon "Sync" -Style "Muted"
                    }
                    else {
                        Write-Verbose "Log rotated to: $RotatedName"
                    }
                }
            }

            if (-not (Test-Path -LiteralPath $candidate)) {
                New-Item -ItemType File -Path $candidate -Force -ErrorAction Stop | Out-Null
            }

            $initializedPath = $candidate
            break
        }
        catch {
            $lastError = $_
            Write-Verbose "Unable to initialize log file '$candidate': $_"
        }
    }

    $Script:EXLogFile = $initializedPath
    if ($initializedPath) {
        Write-Verbose "Log file set: $initializedPath"
    }
    elseif ($lastError) {
        Write-Verbose "File logging disabled: $lastError"
    }
}

function Get-EXLogFile {
    <#
    .SYNOPSIS
    Returns the current log file path.
    #>
    return $Script:EXLogFile
}
