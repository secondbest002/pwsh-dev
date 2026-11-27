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
        [DEPRECATED] Legacy Instagram session setup helper.
    .DESCRIPTION
        Deprecated in favor of Set-IGAuth / Get-IGAuth / Test-IGAuth.
        Supports either Cookie-based auth or legacy interactive Instaloader login.
    .PARAMETER Username
        Instagram username (For legacy Login method).
    .PARAMETER CookiePath
        Path to explicit cookies.txt file.
    #>
    [CmdletBinding(DefaultParameterSetName = "Login")]
    param(
        [Parameter(ParameterSetName = "Login", Mandatory, Position = 0)]
        [string]$Username,

        [Parameter(ParameterSetName = "Cookie", Mandatory)]
        [string]$CookiePath
    )

    Write-Warning "Initialize-IGSession is deprecated and no longer exported. Use 'Set-IGAuth -Browser firefox' or 'Set-IGAuth -CookiePath <path>' instead."

    if ($PSCmdlet.ParameterSetName -eq "Cookie") {
        if (-not (Test-Path $CookiePath)) {
            Write-Error "Cookie file not found at: $CookiePath"
            return
        }

        if (Get-Command Set-IGAuth -ErrorAction SilentlyContinue) {
            Set-IGAuth -CookiePath $CookiePath
        }
        else {
            Set-DLConfig -Key "InstagramCookiePath" -Value $CookiePath
            Set-DLConfig -Key "InstagramBrowser" -Value $null
        }
    }
    else {
        # Legacy Login
        Write-Host "󰌆 Starting instaloader login for @$Username..." -ForegroundColor Cyan
        Write-Host "   You will be prompted for your password." -ForegroundColor Gray
        Write-Host "   󰀦  WARNING: Frequent logins may trigger Soft Ban. Use Cookies if possible." -ForegroundColor DarkYellow

        $InstaloaderExe = $null
        if ($Script:DLPythonPath) {
            $VenvInstaloader = Join-Path (Split-Path $Script:DLPythonPath -Parent) "instaloader.exe"
            if (Test-Path $VenvInstaloader) { $InstaloaderExe = $VenvInstaloader }
        }
        if (-not $InstaloaderExe) {
            $Cmd = Get-Command instaloader -ErrorAction SilentlyContinue
            if ($Cmd) { $InstaloaderExe = $Cmd.Source }
        }

        if ($InstaloaderExe) {
            & $InstaloaderExe --login=$Username
        }
        elseif ($Script:DLPythonPath -and (Test-Path $Script:DLPythonPath)) {
            & $Script:DLPythonPath -m instaloader --login=$Username
        }
        else {
            Write-Error "instaloader is not available in PATH or Downloader .venv."
            return
        }

        if ($LASTEXITCODE -ne 0) {
            Write-Warning "instaloader login exited with code $LASTEXITCODE."
            return
        }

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
