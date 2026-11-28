# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Sorter.ps1 :: Smart File Organization System                                 ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# SORT PATTERNS
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLSortPatterns = @{
    ByDate        = "{Year}\{Month}\{Title}.{ext}"
    ByChannel     = "{Channel}\{Title}.{ext}"
    ByPlatform    = "{Platform}\{Year}\{Title}.{ext}"
    ByFormat      = "{Format}\{Title}.{ext}"
    ByCreatorDate = "{Channel}\{Year}-{Month}\{Title}.{ext}"
    ByResolution  = "{Resolution}\{Channel}\{Title}.{ext}"
    FlatCode      = "{Code} - {Title}.{ext}"
}

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-SafeFileName {
    <#
    .SYNOPSIS
        Sanitizes a string to be safe for use as a filename.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param([string]$Name)

    # Remove invalid characters
    $InvalidChars = [System.IO.Path]::GetInvalidFileNameChars() -join ''
    $InvalidRegex = "[{0}]" -f [regex]::Escape($InvalidChars)
    $Safe = $Name -replace $InvalidRegex, '_'

    # Remove path traversal attempts
    $Safe = $Safe -replace '\.\.', '_'

    # Trim and limit length
    $Safe = $Safe.Trim()
    if ($Safe.Length -gt 200) {
        $Safe = $Safe.Substring(0, 200)
    }

    # Handle empty result
    if ([string]::IsNullOrWhiteSpace($Safe)) {
        $Safe = "download_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
    }

    return $Safe
}

function Get-FormatCategory {
    <#
    .SYNOPSIS
        Determines the format category based on file extension.
    #>
    param([string]$Extension)

    $VideoExtensions = @('.mp4', '.mkv', '.webm', '.avi', '.mov', '.flv')
    $AudioExtensions = @('.mp3', '.m4a', '.aac', '.flac', '.wav', '.opus', '.ogg')
    $ImageExtensions = @('.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp')

    $Ext = $Extension.ToLower()
    if (-not $Ext.StartsWith('.')) { $Ext = ".$Ext" }

    if ($Ext -in $VideoExtensions) { return "Videos" }
    if ($Ext -in $AudioExtensions) { return "Music" }
    if ($Ext -in $ImageExtensions) { return "Images" }

    return "Other"
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLSortedPath {
    <#
    .SYNOPSIS
        Generates the sorted output path for a download.
    .DESCRIPTION
        Applies the configured sort pattern to generate the final destination
        path for a downloaded file. Handles all variable substitutions and
        ensures path safety.
    .PARAMETER Title
        Media title (will be sanitized).
    .PARAMETER Extension
        File extension (with or without dot).
    .PARAMETER Platform
        Platform name (Instagram, MissAV, LeakGallery).
    .PARAMETER Channel
        Channel/uploader name (optional).
    .PARAMETER Date
        Download/upload date (optional, defaults to now).
    .PARAMETER BasePath
        Base download directory (optional, uses config default).
    .PARAMETER Pattern
        Sort pattern to use (optional, uses config default).
    .EXAMPLE
        Get-DLSortedPath -Title "My Video" -Extension "mp4" -Platform "Instagram" -Channel "user"
        # Returns: D:\Downloads\Media\2026\01\My Video.mp4 (ByDate pattern)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$Extension,

        [Parameter(Mandatory)]
        [string]$Platform,

        [string]$Channel = "Unknown",

        [object]$Date = (Get-Date),

        [string]$BasePath,

        [ValidateSet("ByDate", "ByChannel", "ByPlatform", "ByFormat", "ByCreatorDate", "ByResolution", "FlatCode", "Custom", "Smart")]
        [string]$Pattern,

        [string]$Resolution = "Unknown",

        [string]$Code = "",

        # When set, returns path only without creating directories
        # Use for path calculation/display; omit during actual download
        [switch]$NoCreate
    )

    # Normalize Date input (Handle YYYYMMDD strings from yt-dlp)
    if ($Date -is [string] -and $Date -match '^\d{8}$') {
        try {
            $Date = [DateTime]::ParseExact($Date, 'yyyyMMdd', [System.Globalization.CultureInfo]::InvariantCulture)
        }
        catch {
            $Date = Get-Date
        }
    }
    elseif ($Date -is [string]) {
        # Try generic parse
        if (-not [DateTime]::TryParse($Date, [ref]$Date)) {
            $Date = Get-Date
        }
    }
    elseif ($Date -isnot [DateTime]) {
        $Date = Get-Date
    }

    if (-not $Pattern) {
        $Pattern = Get-DLConfig -Key "SortPattern"
    }

    # Get pattern template
    if ($Pattern -eq "Custom") {
        $Template = Get-DLConfig -Key "CustomPattern"
    }
    elseif ($Pattern -eq "Smart") {
        # Smart Logic: Platform-Specific Behavior
        switch ($Platform) {
            "Instagram" {
                # Structure: InstagramPath\User\Type\File
                $Template = "{Channel}\{Format}\{Title}.{ext}"
                $BasePath = Get-DLConfig -Key "InstagramPath"
            }
            "MissAV" {
                # Structure: JAVStoragePath\Title.ext
                $Template = "{Title}.{ext}"
                $BasePath = Get-DLConfig -Key "JAVStoragePath"
            }
            "LeakGallery" {
                # Structure: LeakGalleryPath\User\Type\File
                $Template = "{Channel}\{Format}\{Title}.{ext}"
                $BasePath = Get-DLConfig -Key "LeakGalleryPath"
            }
            Default {
                # Fail-fast: Unknown platforms should be handled explicitly
                throw "Unknown platform '$Platform'. Supported: Instagram, MissAV, LeakGallery."
            }
        }
    }
    else {
        $Template = $Script:DLSortPatterns[$Pattern]
    }
    
    # -----------------------------------------------------------
    # CRITICAL: If Smart pattern logic didn't trigger (Default case)
    # or other patterns, ensure BasePath has a value.
    if (-not $BasePath) {
        $BasePath = Get-DLConfig -Key "DefaultPath"
    }

    # Prepare extension
    $Ext = $Extension.TrimStart('.')

    # Prepare substitution values
    $SafeCode = if ([string]::IsNullOrWhiteSpace($Code)) { "UNKNOWN" } else { Get-SafeFileName -Name $Code }
    $Values = @{
        Year       = $Date.ToString("yyyy")
        Month      = $Date.ToString("MM")
        Day        = $Date.ToString("dd")
        Title      = Get-SafeFileName -Name $Title
        ext        = $Ext
        Platform   = Get-SafeFileName -Name $Platform
        Channel    = Get-SafeFileName -Name $Channel
        Format     = Get-FormatCategory -Extension $Ext
        Resolution = Get-SafeFileName -Name $Resolution
        Code       = $SafeCode
    }

    # Apply substitutions
    $RelativePath = $Template
    foreach ($Key in $Values.Keys) {
        $RelativePath = $RelativePath -replace "\{$Key\}", $Values[$Key]
    }

    if ([System.IO.Path]::IsPathRooted($RelativePath)) {
        throw "[Sorter] Resolved output path escapes base directory: '$RelativePath'"
    }

    # Build full path & enforce base directory containment
    $FullPath = Join-Path $BasePath $RelativePath
    $FullBase = [System.IO.Path]::GetFullPath($BasePath).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $FullTarget = [System.IO.Path]::GetFullPath($FullPath)
    if (-not $FullTarget.StartsWith($FullBase, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "[Sorter] Resolved output path escapes base directory: '$FullPath'"
    }

    # Only create directory if NOT in NoCreate mode
    if (-not $NoCreate) {
        $Directory = Split-Path $FullPath -Parent
        if (-not (Test-Path $Directory)) {
            New-Item -Path $Directory -ItemType Directory -Force | Out-Null
        }
    }

    return $FullPath
}

function Get-DLAvailablePatterns {
    <#
    .SYNOPSIS
        Lists available sort patterns with examples.
    .EXAMPLE
        Get-DLAvailablePatterns
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    [CmdletBinding()]
    param()

    $ExampleValues = @{
        Title    = "My Video"
        ext      = "mp4"
        Platform = "Instagram"
        Channel  = "MyChannel"
        Year     = (Get-Date).ToString("yyyy")
        Month    = (Get-Date).ToString("MM")
        Format   = "Videos"
    }

    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($PatternName in $Script:DLSortPatterns.Keys) {
        $Template = $Script:DLSortPatterns[$PatternName]
        $Example = $Template

        foreach ($Key in $ExampleValues.Keys) {
            $Example = $Example -replace "\{$Key\}", $ExampleValues[$Key]
        }

        $Results.Add([PSCustomObject]@{
                Name     = $PatternName
                Template = $Template
                Example  = $Example
            })
    }

    # Add custom if set
    $CustomPattern = Get-DLConfig -Key "CustomPattern"
    if ($CustomPattern) {
        $Example = $CustomPattern
        foreach ($Key in $ExampleValues.Keys) {
            $Example = $Example -replace "\{$Key\}", $ExampleValues[$Key]
        }

        $Results.Add([PSCustomObject]@{
                Name     = "Custom"
                Template = $CustomPattern
                Example  = $Example
            })
    }

    return $Results
}

function Test-DLPathSafety {
    <#
    .SYNOPSIS
        Validates a path for safety (no traversal, valid characters).
    .PARAMETER Path
        Path to validate.
    .EXAMPLE
        Test-DLPathSafety -Path "C:\Users\Name\..\..\..\sensitive"
        # Returns $false
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # Check for path traversal
    if ($Path -match '\.\.[\\/]') {
        return $false
    }

    # Check for null bytes
    if ($Path -match '\x00') {
        return $false
    }

    # Verify it resolves to a valid location
    try {
        $Resolved = [System.IO.Path]::GetFullPath($Path)
        $BasePath = Get-DLConfig -Key "DefaultPath"
        $BaseResolved = [System.IO.Path]::GetFullPath($BasePath)

        # Ensure path is within base directory
        return $Resolved.StartsWith($BaseResolved, [StringComparison]::OrdinalIgnoreCase)
    }
    catch {
        return $false
    }
}
