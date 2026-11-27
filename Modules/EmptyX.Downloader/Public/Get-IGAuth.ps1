function Get-DLModuleRootPath {
    <#
    .SYNOPSIS
        Resolves the EmptyX.Downloader module root directory.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ($Script:DLModuleRoot) {
        return $Script:DLModuleRoot
    }
    return (Split-Path $PSScriptRoot -Parent)
}

function Split-IGBrowserSpec {
    <#
    .SYNOPSIS
        Splits a '<browser>:<profile>' specification into browser and profile parts.
    #>
    [CmdletBinding()]
    param([string]$BrowserSpec)

    if ([string]::IsNullOrWhiteSpace($BrowserSpec)) {
        return [PSCustomObject]@{
            Browser = $null
            Profile = $null
        }
    }

    $Trimmed = $BrowserSpec.Trim()
    if ($Trimmed -match '^([^:]+):(.*)$') {
        $ParsedProfile = $Matches[2].Trim()
        return [PSCustomObject]@{
            Browser = $Matches[1].Trim().ToLowerInvariant()
            Profile = if ($ParsedProfile) { $ParsedProfile } else { $null }
        }
    }

    return [PSCustomObject]@{
        Browser = $Trimmed.ToLowerInvariant()
        Profile = $null
    }
}

function Get-IGChromiumGuidanceText {
    <#
    .SYNOPSIS
        Returns standard Windows Chromium cookie resilience guidance.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$BrowserName = "chromium")

    return "Windows Chromium ($BrowserName) uses SQLite database locks while running and Chromium v127+ App-Bound Encryption (DPAPI), which frequently blocks cookie extraction. Recommended: use a dedicated Firefox profile ('Set-IGAuth -Browser firefox -BrowserProfile <name>') or an exported Netscape cookies.txt ('Set-IGAuth -CookiePath <path>')."
}

function Get-GalleryDLBinaryVersion {
    <#
    .SYNOPSIS
        Extracts the version string from a gallery-dl binary.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$BinaryPath)

    try {
        if (-not (Test-Path $BinaryPath -PathType Leaf)) {
            return $null
        }
        $FirstLine = & $BinaryPath --version 2>&1 | Select-Object -First 1
        if ($null -ne $FirstLine -and ([string]$FirstLine) -match '(\d+(?:\.\d+)+)') {
            return $Matches[1]
        }
    }
    catch {
        Write-Verbose "[IGAuth] Failed reading gallery-dl version from '$BinaryPath': $_"
    }
    return $null
}

function Get-GalleryDLToolStatus {
    <#
    .SYNOPSIS
        Resolves module .venv gallery-dl vs global PATH gallery-dl and detects drift.
    #>
    [CmdletBinding()]
    param()

    $ModuleRoot = Get-DLModuleRootPath
    $PythonDir = Join-Path $ModuleRoot "Private\Resources\Python"
    $VenvPath = if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        Join-Path $PythonDir ".venv\Scripts\gallery-dl.exe"
    }
    else {
        Join-Path $PythonDir ".venv/bin/gallery-dl"
    }

    $VenvExists = Test-Path $VenvPath -PathType Leaf
    $VenvVersion = if ($VenvExists) { Get-GalleryDLBinaryVersion -BinaryPath $VenvPath } else { $null }

    $GlobalCmd = Get-Command "gallery-dl" -ErrorAction SilentlyContinue | Where-Object {
        $_.Source -and ($_.Source -ne $VenvPath)
    } | Select-Object -First 1
    $GlobalPath = if ($GlobalCmd) { $GlobalCmd.Source } else { $null }
    $GlobalVersion = if ($GlobalPath) { Get-GalleryDLBinaryVersion -BinaryPath $GlobalPath } else { $null }

    $Warnings = [System.Collections.Generic.List[string]]::new()
    $Differs = $false
    $GlobalIsNewer = $false

    if (-not $VenvExists) {
        $Warnings.Add("Module .venv gallery-dl not found at '$VenvPath'. Run 'Update-DLTools' or 'Initialize-DLPython' to install dependencies.")
    }
    elseif ($GlobalVersion -and $VenvVersion -and ($GlobalVersion -ne $VenvVersion)) {
        $Differs = $true
        $ParsedVenv = $null
        $ParsedGlobal = $null
        if ([version]::TryParse($VenvVersion, [ref]$ParsedVenv) -and [version]::TryParse($GlobalVersion, [ref]$ParsedGlobal)) {
            $GlobalIsNewer = ($ParsedGlobal -gt $ParsedVenv)
        }

        if ($GlobalIsNewer) {
            $Warnings.Add("Global PATH gallery-dl ($GlobalVersion) is newer than module .venv gallery-dl ($VenvVersion). Run 'Update-DLTools' (dl-update) to upgrade .venv.")
        }
        else {
            $Warnings.Add("Global PATH gallery-dl ($GlobalVersion at '$GlobalPath') differs from module .venv gallery-dl ($VenvVersion at '$VenvPath'). EmptyX.Downloader executes .venv.")
        }
    }

    return [PSCustomObject]@{
        VenvPath      = if ($VenvExists) { $VenvPath } else { $null }
        ExpectedPath  = $VenvPath
        VenvExists    = $VenvExists
        VenvVersion   = $VenvVersion
        GlobalPath    = $GlobalPath
        GlobalVersion = $GlobalVersion
        Differs       = $Differs
        GlobalIsNewer = $GlobalIsNewer
        Warnings      = @($Warnings)
    }
}

function Resolve-IGEffectiveAuth {
    <#
    .SYNOPSIS
        Resolves Instagram authentication using canonical 5-tier precedence matching Get-Instagram.
    #>
    [CmdletBinding()]
    param(
        [string]$Cookies,
        [string]$BrowserCookies,
        [string]$BrowserProfile
    )

    $ConfigCookie = Get-DLConfig -Key "InstagramCookiePath"
    $ConfigBrowser = Get-DLConfig -Key "InstagramBrowser"

    if ($Cookies) {
        $Exists = Test-Path $Cookies -PathType Leaf
        return [PSCustomObject]@{
            AuthKind       = "CookieFile"
            AuthSource     = "CLI-Cookies"
            AuthMode       = "Cookie File ($Cookies)"
            CookiePath     = $Cookies
            CookieExists   = $Exists
            Browser        = $null
            BrowserName    = $null
            BrowserProfile = $null
            IsAnonymous    = $false
        }
    }

    if ($BrowserCookies) {
        $EffectiveBrowser = if (Get-Command Resolve-IGBrowserSpec -ErrorAction SilentlyContinue) {
            Resolve-IGBrowserSpec -BrowserSpec $BrowserCookies -BrowserProfile $BrowserProfile
        }
        else {
            $SeedParts = Split-IGBrowserSpec -BrowserSpec $BrowserCookies
            if ($BrowserProfile -and -not [string]::IsNullOrWhiteSpace($BrowserProfile)) {
                "$($SeedParts.Browser):$($BrowserProfile.Trim())"
            }
            elseif ($SeedParts.Profile) {
                "$($SeedParts.Browser):$($SeedParts.Profile)"
            }
            else {
                $SeedParts.Browser
            }
        }
        $Parts = Split-IGBrowserSpec -BrowserSpec $EffectiveBrowser
        return [PSCustomObject]@{
            AuthKind       = "Browser"
            AuthSource     = "CLI-Browser"
            AuthMode       = "Browser Session ($EffectiveBrowser)"
            CookiePath     = $null
            CookieExists   = $false
            Browser        = $EffectiveBrowser
            BrowserName    = $Parts.Browser
            BrowserProfile = $Parts.Profile
            IsAnonymous    = $false
        }
    }

    $ConfigCookieExists = [bool]($ConfigCookie -and (Test-Path $ConfigCookie -PathType Leaf))
    if ($ConfigCookieExists) {
        $Parts = Split-IGBrowserSpec -BrowserSpec $ConfigBrowser
        return [PSCustomObject]@{
            AuthKind       = "CookieFile"
            AuthSource     = "Config-CookieFile"
            AuthMode       = "Cookie File ($ConfigCookie)"
            CookiePath     = $ConfigCookie
            CookieExists   = $true
            Browser        = $ConfigBrowser
            BrowserName    = $Parts.Browser
            BrowserProfile = $Parts.Profile
            IsAnonymous    = $false
        }
    }

    if ($ConfigBrowser) {
        $Parts = Split-IGBrowserSpec -BrowserSpec $ConfigBrowser
        return [PSCustomObject]@{
            AuthKind       = "Browser"
            AuthSource     = "Config-Browser"
            AuthMode       = "Browser Session ($ConfigBrowser)"
            CookiePath     = $ConfigCookie
            CookieExists   = $false
            Browser        = $ConfigBrowser
            BrowserName    = $Parts.Browser
            BrowserProfile = $Parts.Profile
            IsAnonymous    = $false
        }
    }

    return [PSCustomObject]@{
        AuthKind       = "Anonymous"
        AuthSource     = "Anonymous"
        AuthMode       = "None (Public Anonymous)"
        CookiePath     = $ConfigCookie
        CookieExists   = $false
        Browser        = $null
        BrowserName    = $null
        BrowserProfile = $null
        IsAnonymous    = $true
    }
}

function Get-IGAuth {
    <#
    .SYNOPSIS
        Displays the current Instagram authentication configuration and .venv gallery-dl status.

    .DESCRIPTION
        Shows effective auth mode matching Get-Instagram precedence (existing CookiePath before Browser),
        configured browser/profile, cookies file path, archive directory, and module .venv vs global gallery-dl versions.

    .EXAMPLE
        Get-IGAuth
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias("ig-status")]
    param()

    $Auth = Resolve-IGEffectiveAuth
    $ArchivePath = Get-DLConfig -Key "InstagramArchivePath"
    $DestPath = Get-DLConfig -Key "InstagramPath"
    $ToolStatus = Get-GalleryDLToolStatus

    foreach ($WarningMsg in $ToolStatus.Warnings) {
        Write-Warning $WarningMsg
    }

    $VenvDisplay = if ($ToolStatus.VenvExists) {
        $VerLabel = if ($ToolStatus.VenvVersion) { $ToolStatus.VenvVersion } else { "unknown" }
        "$VerLabel ($($ToolStatus.VenvPath))"
    }
    else {
        "(Not found at $($ToolStatus.ExpectedPath))"
    }

    $GlobalDisplay = if ($ToolStatus.GlobalPath) {
        $GVerLabel = if ($ToolStatus.GlobalVersion) { $ToolStatus.GlobalVersion } else { "unknown" }
        "$GVerLabel ($($ToolStatus.GlobalPath))"
    }
    else {
        "(Not found in PATH)"
    }

    Write-Host ""
    Write-Host "+======================================================+" -ForegroundColor Cyan
    Write-Host "|        EmptyX Instagram Auth Status                  |" -ForegroundColor Cyan
    Write-Host "+======================================================+" -ForegroundColor Cyan
    Write-Host "  Auth Mode      : $($Auth.AuthMode)" -ForegroundColor Yellow
    Write-Host "  Browser        : $(if ($Auth.Browser) { $Auth.Browser } else { '(Not set)' })" -ForegroundColor Gray
    if ($Auth.BrowserProfile) {
        Write-Host "  BrowserProfile : $($Auth.BrowserProfile)" -ForegroundColor Gray
    }
    Write-Host "  Cookie File    : $(if ($Auth.CookiePath) { $Auth.CookiePath } else { '(Not set)' })" -ForegroundColor Gray
    Write-Host "  Cookie Valid   : $(if ($Auth.CookieExists) { 'Yes (Found)' } else { 'No' })" -ForegroundColor Gray
    Write-Host "  Download Dir   : $DestPath" -ForegroundColor Gray
    Write-Host "  Archive DB     : $ArchivePath" -ForegroundColor Gray
    Write-Host "  Venv gallery-dl: $VenvDisplay" -ForegroundColor Gray
    Write-Host "  PATH gallery-dl: $GlobalDisplay" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Tip: To set browser login: Set-IGAuth -Browser firefox [-BrowserProfile <name>]" -ForegroundColor DarkGray
    Write-Host "     To set cookie file   : Set-IGAuth -CookiePath 'C:\path\to\cookies.txt'" -ForegroundColor DarkGray
    Write-Host "     To run health check  : Test-IGAuth (ig-check)`n" -ForegroundColor DarkGray

    return [PSCustomObject]@{
        AuthMode               = $Auth.AuthMode
        Browser                = $Auth.Browser
        BrowserProfile         = $Auth.BrowserProfile
        CookiePath             = $Auth.CookiePath
        CookieExists           = $Auth.CookieExists
        DownloadPath           = $DestPath
        ArchivePath            = $ArchivePath
        VenvGalleryDLPath      = $ToolStatus.VenvPath
        VenvGalleryDLVersion   = $ToolStatus.VenvVersion
        GlobalGalleryDLPath    = $ToolStatus.GlobalPath
        GlobalGalleryDLVersion = $ToolStatus.GlobalVersion
        Warnings               = @($ToolStatus.Warnings)
    }
}
