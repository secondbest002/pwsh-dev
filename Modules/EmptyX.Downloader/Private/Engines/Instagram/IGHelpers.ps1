# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  IGHelpers.ps1 :: Shared Instagram Logic                                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
param()

function Test-IGPrerequisites {
    <#
    .SYNOPSIS
        Checks if Instagram download prerequisites are available.
    .DESCRIPTION
        Uses centralized Resolve-DLTool for intelligent tool discovery.
    #>
    $GalleryDL = Resolve-DLTool -Name "gallery-dl"
    $HasInstaloader = $null -ne (Get-Command "instaloader" -ErrorAction SilentlyContinue)

    return @{
        GalleryDL       = $GalleryDL.Found
        GalleryDLInfo   = $GalleryDL  # Rich info for debugging
        Instaloader     = $HasInstaloader
        CanDownload     = $GalleryDL.Found
    }
}

function Get-IGUsernameFromInput {
    param([Parameter(Mandatory)][string]$InputValue)

    $InputValue = $InputValue.Trim()
    $UrlPattern = '^(?:https?://)?(?:www\.)?instagram\.com/([^/?#]+)/?.*$'

    if ($InputValue -match $UrlPattern) {
        $Username = $Matches[1]
        $ReservedPaths = @('p', 'reel', 'reels', 'stories', 'explore', 'accounts', 'direct', 'tv')
        if ($Username -in $ReservedPaths) {
            Write-Warning "This looks like a post/reel URL, not a profile."
            return $null
        }
        return $Username
    }

    if ($InputValue -match '^[a-zA-Z0-9._]+$') {
        return $InputValue
    }

    Write-Warning "Could not parse Instagram input: $InputValue"
    return $null
}

function Get-IGOutputPath {
    param(
        [Parameter(Mandatory)][string]$Username,
        [string]$BasePath
    )

    if (-not $BasePath) {
        $BasePath = Get-DLConfig -Key "DefaultPath"
    }

    $OutputPath = Join-Path $BasePath "Instagram"
    $OutputPath = Join-Path $OutputPath $Username

    if (-not (Test-Path $OutputPath)) {
        New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null
    }

    return $OutputPath
}

function Initialize-IGSession {
    <#
    .SYNOPSIS
        Setup Instagram session for authenticated access.
    .DESCRIPTION
        Supports either Cookie-based auth (Recommended) or interactive Login (Legacy).
    .PARAMETER Username
        Instagram username (For Login method).
    .PARAMETER CookiePath
        Path to explicit cookies.txt file.
    #>
    [CmdletBinding(DefaultParameterSetName = "Login")]
    [Alias("ig-login")]
    param(
        [Parameter(ParameterSetName = "Login", Mandatory, Position = 0)]
        [string]$Username,

        [Parameter(ParameterSetName = "Cookie", Mandatory)]
        [string]$CookiePath
    )

    if ($PSCmdlet.ParameterSetName -eq "Cookie") {
        if (-not (Test-Path $CookiePath)) {
            Write-Error "Cookie file not found at: $CookiePath"
            return
        }

        # Save to config
        Set-DLConfig -Key "InstagramCookiePath" -Value $CookiePath
        Write-Host "󰄬 Cookie path saved. Utils will use this session." -ForegroundColor Cyan
    }
    else {
        # Legacy Login
        Write-Host "󰌆 Starting instaloader login for @$Username..." -ForegroundColor Cyan
        Write-Host "   You will be prompted for your password." -ForegroundColor Gray
        Write-Host "   󰀦  WARNING: Frequent logins may trigger Soft Ban. Use Cookies if possible." -ForegroundColor DarkYellow

        & instaloader --login=$Username

        Write-Host ""
        Write-Host "󰄬 Session saved." -ForegroundColor Cyan

        # Save to config
        Set-DLConfig -Key "LastRegisteredIGUser" -Value $Username
    }
}

function Get-IGRandomUserAgent {
    <#
    .SYNOPSIS
        Returns a random high-quality User-Agent for Instagram requests.
    #>
    $Agents = @(
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/119.0.0.0 Safari/537.36",
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/118.0.0.0 Safari/537.36",
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/119.0.0.0 Safari/537.36",
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/119.0",
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/117.0.0.0 Safari/537.36 Edg/117.0.2045.60"
    )
    return $Agents | Get-Random
}
