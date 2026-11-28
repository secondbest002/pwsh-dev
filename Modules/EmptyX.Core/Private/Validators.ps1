# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Validators.ps1 :: Input Validation Primitives                               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Assert-EXPath {
    <#
    .SYNOPSIS
    Validate that a path exists. Optionally create it if missing.
    .DESCRIPTION
    Guard clause for path validation. Returns the resolved path if valid,
    throws a standardized EXError if invalid.
    .PARAMETER Path
    The path to validate.
    .PARAMETER Type
    Expected type: File, Directory, or Any (default).
    .PARAMETER Create
    If set and path is a directory, create it if missing.
    .PARAMETER AllowEmpty
    If set, allows empty/null path input (returns $null instead of throwing).
    .EXAMPLE
    Assert-EXPath -Path "C:\Downloads" -Type Directory -Create
    Assert-EXPath -Path "config.json" -Type File
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowEmptyString()]
        [string]$Path,

        [Parameter()]
        [ValidateSet("File", "Directory", "Any")]
        [string]$Type = "Any",

        [Parameter()]
        [switch]$Create,

        [Parameter()]
        [switch]$AllowEmpty
    )

    # Handle empty input
    if ([string]::IsNullOrWhiteSpace($Path)) {
        if ($AllowEmpty) {
            return $null
        }
        throw (New-EXError -Code "EX_PATH_EMPTY" -Message "Path cannot be empty" -Source "Assert-EXPath")
    }

    # Security: Block path traversal attacks by segment (allows filenames like v1..2.txt)
    if ($Path -match '(^|[\\/])\.\.([\\/]|$)' -or $Path -match '[<>"|?*]') {
        throw (New-EXError -Code "EX_PATH_INVALID" -Message "Path contains invalid characters or traversal patterns: $Path" -Source "Assert-EXPath")
    }

    # Check existence
    $Exists = Test-Path -LiteralPath $Path

    if (-not $Exists) {
        if ($Create -and $Type -eq "Directory") {
            try {
                New-Item -ItemType Directory -Path $Path -Force | Out-Null
                Write-EXLog -Message "Created directory: $Path" -Level Info -Source "Assert-EXPath"
                return (Resolve-Path -LiteralPath $Path).Path
            }
            catch {
                throw (New-EXError -Code "EX_PATH_CREATE_FAILED" -Message "Failed to create directory: $Path. Error: $_" -Source "Assert-EXPath")
            }
        }
        throw (New-EXError -Code "EX_PATH_NOT_FOUND" -Message "Path does not exist: $Path" -Source "Assert-EXPath")
    }

    # Type validation
    $Item = Get-Item -LiteralPath $Path
    if ($Type -eq "File" -and $Item.PSIsContainer) {
        throw (New-EXError -Code "EX_PATH_TYPE_MISMATCH" -Message "Expected file but found directory: $Path" -Source "Assert-EXPath")
    }
    if ($Type -eq "Directory" -and -not $Item.PSIsContainer) {
        throw (New-EXError -Code "EX_PATH_TYPE_MISMATCH" -Message "Expected directory but found file: $Path" -Source "Assert-EXPath")
    }

    return $Item.FullName
}

function Assert-EXUrl {
    <#
    .SYNOPSIS
    Validate URL format and optionally check reachability.
    .DESCRIPTION
    Guard clause for URL validation. Returns $true if valid, throws EXError if invalid.
    .PARAMETER Url
    The URL string to validate.
    .PARAMETER CheckReachable
    If set, performs a HEAD request to verify the URL is reachable.
    .PARAMETER AllowedSchemes
    List of allowed URL schemes. Default: http, https.
    .PARAMETER TimeoutSeconds
    Timeout for reachability check. Default: 5 seconds.
    .EXAMPLE
    Assert-EXUrl -Url "https://example.com"
    Assert-EXUrl -Url "https://api.example.com" -CheckReachable
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Url,

        [Parameter()]
        [switch]$CheckReachable,

        [Parameter()]
        [string[]]$AllowedSchemes = @("http", "https"),

        [Parameter()]
        [int]$TimeoutSeconds = 5
    )

    # Basic format validation
    try {
        $Uri = [System.Uri]::new($Url)
    }
    catch {
        throw (New-EXError -Code "EX_URL_MALFORMED" -Message "Invalid URL format: $Url" -Source "Assert-EXUrl")
    }

    # Scheme validation
    if ($Uri.Scheme -notin $AllowedSchemes) {
        throw (New-EXError -Code "EX_URL_SCHEME_INVALID" -Message "URL scheme '$($Uri.Scheme)' not allowed. Allowed: $($AllowedSchemes -join ', ')" -Source "Assert-EXUrl")
    }

    # Host validation
    if ([string]::IsNullOrWhiteSpace($Uri.Host)) {
        throw (New-EXError -Code "EX_URL_NO_HOST" -Message "URL has no host: $Url" -Source "Assert-EXUrl")
    }

    # Reachability check (optional)
    if ($CheckReachable) {
        try {
            $Response = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec $TimeoutSeconds -UseBasicParsing -ErrorAction Stop
            if ($Response.StatusCode -ge 400) {
                throw (New-EXError -Code "EX_URL_UNREACHABLE" -Message "URL returned HTTP $($Response.StatusCode): $Url" -Source "Assert-EXUrl")
            }
        }
        catch [System.Net.Http.HttpRequestException], [Microsoft.PowerShell.Commands.HttpResponseException], [System.Net.WebException] {
            throw (New-EXError -Code "EX_URL_UNREACHABLE" -Message "URL is not reachable: $Url. Error: $($_.Exception.Message)" -Source "Assert-EXUrl")
        }
        catch {
            if ($_.TargetObject -and (Test-EXError $_.TargetObject)) {
                throw
            }
            throw (New-EXError -Code "EX_URL_UNREACHABLE" -Message "URL is not reachable: $Url. Error: $($_.Exception.Message)" -Source "Assert-EXUrl")
        }
    }

    return $true
}
