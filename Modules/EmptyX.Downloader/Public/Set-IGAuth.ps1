if (-not (Get-Command Get-GalleryDLToolStatus -ErrorAction SilentlyContinue)) {
    $GetIGAuthHelper = Join-Path $PSScriptRoot "Get-IGAuth.ps1"
    if (Test-Path $GetIGAuthHelper -PathType Leaf) {
        . $GetIGAuthHelper
    }
}

function Set-IGAuth {
    <#
    .SYNOPSIS
        Configures authentication for the Instagram Specialist Downloader.

    .DESCRIPTION
        Saves cookie or browser session settings permanently to the module configuration.
        Supports optional -BrowserProfile to target isolated browser profiles (stored as '<browser>:<profile>'),
        surfaces Windows Chromium SQLite lock / App-Bound Encryption resilience guidance,
        and checks module .venv gallery-dl readiness.

    .PARAMETER Browser
        The web browser to extract logged-in Instagram cookies from:
        chrome, firefox, edge, brave, opera, vivaldi.

    .PARAMETER BrowserProfile
        Optional browser profile name (e.g., 'ig-archive', 'default-release', 'Profile 2').
        Stored as '<browser>:<profile>' in InstagramBrowser.

    .PARAMETER CookiePath
        Path to an exported Netscape-format cookies.txt file.

    .PARAMETER Clear
        Removes saved authentication configuration.

    .EXAMPLE
        # Use cookies from a dedicated Firefox profile:
        Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"

    .EXAMPLE
        # Use an exported cookies.txt file:
        Set-IGAuth -CookiePath "C:\Users\EmptyX\Downloads\instagram_cookies.txt"

    .EXAMPLE
        # Clear saved authentication:
        Set-IGAuth -Clear
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(DefaultParameterSetName = "Browser", SupportsShouldProcess = $true)]
    [Alias("ig-auth", "ig-login")]
    param(
        [Parameter(ParameterSetName = "Browser", Mandatory = $true, Position = 0)]
        [ValidateSet("chrome", "firefox", "edge", "brave", "opera", "vivaldi")]
        [string]$Browser,

        [Parameter(ParameterSetName = "Browser", Mandatory = $false)]
        [string]$BrowserProfile,

        [Parameter(ParameterSetName = "CookieFile", Mandatory = $true, Position = 0)]
        [string]$CookiePath,

        [Parameter(ParameterSetName = "Clear", Mandatory = $true)]
        [switch]$Clear
    )

    if ($Clear) {
        if ($PSCmdlet.ShouldProcess("InstagramAuthConfig", "Clear saved Instagram authentication")) {
            Set-DLConfig -Key "InstagramBrowser" -Value $null
            Set-DLConfig -Key "InstagramCookiePath" -Value $null
            Write-Host "[OK] Instagram authentication cleared." -ForegroundColor Cyan
        }
        return
    }

    if ($PSCmdlet.ParameterSetName -eq "Browser") {
        $NormalizedBrowser = $Browser.ToLowerInvariant()
        $BrowserValue = if (-not [string]::IsNullOrWhiteSpace($BrowserProfile)) {
            "$($NormalizedBrowser):$($BrowserProfile.Trim())"
        }
        else {
            $NormalizedBrowser
        }

        if ($PSCmdlet.ShouldProcess("InstagramAuthConfig", "Set Instagram browser to '$BrowserValue'")) {
            Set-DLConfig -Key "InstagramBrowser" -Value $BrowserValue
            Set-DLConfig -Key "InstagramCookiePath" -Value $null
            Write-Host "[OK] Instagram authentication set to browser: '$BrowserValue'" -ForegroundColor Green
            Write-Host "     The downloader will read session cookies via --cookies-from-browser $BrowserValue." -ForegroundColor Gray

            $ChromiumBrowsers = @("chrome", "edge", "brave", "opera", "vivaldi")
            if ($NormalizedBrowser -in $ChromiumBrowsers) {
                $Guidance = Get-IGChromiumGuidanceText -BrowserName $NormalizedBrowser
                Write-Warning $Guidance
                Write-Host "  [!] Tip: Prefer Firefox ('Set-IGAuth -Browser firefox') or Netscape cookies.txt ('Set-IGAuth -CookiePath <path>')." -ForegroundColor Yellow
            }
        }
    }
    elseif ($PSCmdlet.ParameterSetName -eq "CookieFile") {
        if (-not (Test-Path $CookiePath -PathType Leaf)) {
            Write-Error "Cookie file not found at: $CookiePath"
            return
        }

        $ResolvedPath = (Resolve-Path $CookiePath).Path
        if ($PSCmdlet.ShouldProcess("InstagramAuthConfig", "Set Instagram cookie file to '$ResolvedPath'")) {
            Set-DLConfig -Key "InstagramCookiePath" -Value $ResolvedPath
            Set-DLConfig -Key "InstagramBrowser" -Value $null
            Write-Host "[OK] Instagram cookies configured from: $ResolvedPath" -ForegroundColor Green
        }
    }

    # Verify module .venv gallery-dl (not only global PATH)
    $ToolStatus = Get-GalleryDLToolStatus
    foreach ($WarningMsg in $ToolStatus.Warnings) {
        Write-Warning $WarningMsg
    }

    if ($ToolStatus.VenvExists) {
        $VerLabel = if ($ToolStatus.VenvVersion) { "v$($ToolStatus.VenvVersion)" } else { "(version unknown)" }
        Write-Host "     Module .venv gallery-dl $VerLabel is ready ($($ToolStatus.VenvPath))." -ForegroundColor Gray
    }
}
