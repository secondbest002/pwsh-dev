if (-not (Get-Command Get-GalleryDLToolStatus -ErrorAction SilentlyContinue)) {
    $GetIGAuthHelper = Join-Path $PSScriptRoot "Get-IGAuth.ps1"
    if (Test-Path $GetIGAuthHelper -PathType Leaf) {
        . $GetIGAuthHelper
    }
}

function Protect-IGAuthLogText {
    <#
    .SYNOPSIS
        Redacts sensitive Instagram cookie and token patterns from diagnostic strings.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ""
    }

    $Redacted = $Text -replace '(?im)^(Cookie|Set-Cookie|Authorization|X-CSRFToken)\s*:\s*.*$', '$1: [REDACTED]'
    $Redacted = $Redacted -replace '(?i)Bearer\s+[A-Za-z0-9._\-+/=]+', 'Bearer [REDACTED]'
    $Redacted = $Redacted -replace '(?i)\b(sessionid|csrftoken|ds_user_id|rur|mid|ig_did|shbid|shbts)=([^;\s"''\)]+)', '$1=[REDACTED]'
    return $Redacted
}

function Invoke-IGAuthOnlineCheck {
    <#
    .SYNOPSIS
        Runs a lightweight gallery-dl --simulate --range 1-1 live auth check via core.auth_check.
    #>
    [CmdletBinding()]
    param(
        [string]$VenvGalleryDLPath,
        [string]$Cookies,
        [string]$Browser,
        [string]$Target = "instagram"
    )

    if (-not $VenvGalleryDLPath -or -not (Test-Path $VenvGalleryDLPath -PathType Leaf)) {
        return [PSCustomObject]@{
            Passed   = $false
            ExitCode = 1
            Message  = "Module .venv gallery-dl binary not found for online check."
        }
    }

    $PyArgs = [System.Collections.Generic.List[string]]::new()
    $PyArgs.Add("-m")
    $PyArgs.Add("core.auth_check")
    if ($Cookies) {
        $PyArgs.Add("--cookies")
        $PyArgs.Add($Cookies)
    }
    elseif ($Browser) {
        $PyArgs.Add("--browser-cookies")
        $PyArgs.Add($Browser)
    }
    else {
        $PyArgs.Add("--anonymous")
    }
    $PyArgs.Add("--online")
    $PyArgs.Add("--target")
    $PyArgs.Add($Target)
    $PyArgs.Add("--json")

    $RawJson = (Invoke-DLPython -ArgumentList $PyArgs.ToArray()) -join "`n"
    try {
        $Report = $RawJson | ConvertFrom-Json -ErrorAction Stop
        $Passed = [bool]$Report.online_check_passed
        $Msg = if ($Report.errors -and $Report.errors.Count -gt 0) {
            ($Report.errors -join "; ")
        }
        elseif ($Passed) {
            "Online simulate check passed."
        }
        else {
            "Online simulate check failed."
        }
        return [PSCustomObject]@{
            Passed   = $Passed
            ExitCode = if ($Passed) { 0 } else { 2 }
            Message  = (Protect-IGAuthLogText -Text $Msg)
        }
    }
    catch {
        return [PSCustomObject]@{
            Passed   = $false
            ExitCode = 1
            Message  = (Protect-IGAuthLogText -Text "Failed parsing online auth check output: $_")
        }
    }
}

function Test-IGAuth {
    <#
    .SYNOPSIS
        Runs pre-flight validation of Instagram authentication and .venv gallery-dl readiness.

    .DESCRIPTION
        Resolves active authentication using the canonical Get-Instagram precedence, validates
        Netscape cookie format, .instagram.com cookies (sessionid, ds_user_id, csrftoken),
        session expiry (warning <= 7 days, failing if expired), running Chromium SQLite lock
        hazards, .venv vs global gallery-dl versions, and optional -Online live simulate check.
        Cookie secrets are never emitted.

    .PARAMETER Cookies
        Optional explicit Netscape cookies.txt path to validate instead of saved config.

    .PARAMETER BrowserCookies
        Optional explicit browser name (or '<browser>:<profile>') to validate instead of saved config.

    .PARAMETER BrowserProfile
        Optional browser profile name to combine with -BrowserCookies.

    .PARAMETER Online
        Performs a live non-destructive '--simulate --range 1-1' check via .venv gallery-dl.

    .PARAMETER Target
        Instagram username or URL used when -Online is specified (default: 'instagram').

    .EXAMPLE
        Test-IGAuth

    .EXAMPLE
        ig-check -Online
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(DefaultParameterSetName = "Config")]
    [Alias("ig-check")]
    param(
        [Parameter(ParameterSetName = "CookieFile", Mandatory = $true, Position = 0)]
        [string]$Cookies,

        [Parameter(ParameterSetName = "Browser", Mandatory = $true)]
        [string]$BrowserCookies,

        [Parameter(ParameterSetName = "Browser")]
        [string]$BrowserProfile,

        [switch]$Online,

        [string]$Target = "instagram"
    )

    $Auth = Resolve-IGEffectiveAuth -Cookies $Cookies -BrowserCookies $BrowserCookies -BrowserProfile $BrowserProfile
    $ToolStatus = Get-GalleryDLToolStatus

    $Warnings = [System.Collections.Generic.List[string]]::new()
    $Errors = [System.Collections.Generic.List[string]]::new()

    foreach ($W in $ToolStatus.Warnings) {
        $Warnings.Add($W)
    }

    $IsValid = $false
    $HasSessionId = $false
    $HasDsUserId = $false
    $HasCsrfToken = $false
    $CookieExpiresInDays = $null

    if ($Auth.AuthKind -eq "CookieFile") {
        if (-not $Auth.CookieExists) {
            $Errors.Add("Cookie file not found: $($Auth.CookiePath)")
            $IsValid = $false
        }
        else {
            $PyOut = (Invoke-DLPython -ArgumentList @(
                "-m", "core.auth_check",
                "--cookies", $Auth.CookiePath,
                "--skip-binary-check",
                "--json"
            )) -join "`n"

            try {
                $Report = $PyOut | ConvertFrom-Json -ErrorAction Stop
                $IsValid = [bool]$Report.is_valid
                $HasSessionId = [bool]$Report.has_sessionid
                $HasDsUserId = [bool]$Report.has_ds_user_id
                $HasCsrfToken = [bool]$Report.has_csrftoken
                $CookieExpiresInDays = $Report.cookie_expires_in_days
                foreach ($W in @($Report.warnings)) {
                    if ($W) { $Warnings.Add((Protect-IGAuthLogText -Text ([string]$W))) }
                }
                foreach ($E in @($Report.errors)) {
                    if ($E) { $Errors.Add((Protect-IGAuthLogText -Text ([string]$E))) }
                }
            }
            catch {
                $IsValid = $false
                $Errors.Add((Protect-IGAuthLogText -Text "Failed running Python cookie validation: $_"))
            }
        }
    }
    elseif ($Auth.AuthKind -eq "Browser") {
        $Supported = @("chrome", "firefox", "edge", "brave", "opera", "vivaldi")
        $ChromiumProcessMap = @{
            chrome  = "chrome"
            edge    = "msedge"
            brave   = "brave"
            opera   = "opera"
            vivaldi = "vivaldi"
        }

        if (-not $Auth.BrowserName -or $Auth.BrowserName -notin $Supported) {
            $IsValid = $false
            $Errors.Add("Unsupported browser '$($Auth.Browser)'. Supported: $($Supported -join ', ').")
        }
        else {
            $IsValid = $true
            if ($ChromiumProcessMap.ContainsKey($Auth.BrowserName)) {
                $ProcName = $ChromiumProcessMap[$Auth.BrowserName]
                $Running = @(Get-Process -Name $ProcName -ErrorAction SilentlyContinue)
                if ($Running.Count -gt 0) {
                    $Warnings.Add("Chromium browser '$($Auth.BrowserName)' ($ProcName.exe) is currently running; active SQLite cookie locks may prevent extraction.")
                }
                $Warnings.Add((Get-IGChromiumGuidanceText -BrowserName $Auth.BrowserName))
            }
        }
    }
    else {
        $IsValid = $false
        $Warnings.Add("Running in Anonymous Mode (no cookies or browser session configured). Stories, Highlights, and private profiles require authentication.")
    }

    if (-not $ToolStatus.VenvExists) {
        $IsValid = $false
    }

    $OnlineChecked = $false
    $OnlineCheckPassed = $null
    if ($Online -and $IsValid) {
        $OnlineChecked = $true
        $OnlineRes = Invoke-IGAuthOnlineCheck `
            -VenvGalleryDLPath $ToolStatus.VenvPath `
            -Cookies $(if ($Auth.AuthKind -eq "CookieFile") { $Auth.CookiePath } else { $null }) `
            -Browser $(if ($Auth.AuthKind -eq "Browser") { $Auth.Browser } else { $null }) `
            -Target $Target

        $OnlineCheckPassed = [bool]$OnlineRes.Passed
        if (-not $OnlineCheckPassed) {
            $IsValid = $false
            if ($OnlineRes.Message) {
                $Errors.Add((Protect-IGAuthLogText -Text ([string]$OnlineRes.Message)))
            }
        }
    }

    $StatusColor = if ($IsValid) { "Green" } else { "Red" }
    $StatusLabel = if ($IsValid) { "VALID" } else { "INVALID" }

    Write-Host ""
    Write-Host "+======================================================+" -ForegroundColor Cyan
    Write-Host "|        EmptyX Instagram Auth Check                   |" -ForegroundColor Cyan
    Write-Host "+======================================================+" -ForegroundColor Cyan
    Write-Host "  Status         : $StatusLabel" -ForegroundColor $StatusColor
    Write-Host "  Auth Mode      : $($Auth.AuthMode)" -ForegroundColor Yellow
    if ($null -ne $CookieExpiresInDays) {
        Write-Host "  Cookie Expiry  : $CookieExpiresInDays day(s)" -ForegroundColor Gray
    }
    Write-Host "  Venv gallery-dl: $(if ($ToolStatus.VenvVersion) { $ToolStatus.VenvVersion } else { '(Missing)' })" -ForegroundColor Gray
    if ($OnlineChecked) {
        Write-Host "  Online Check   : $(if ($OnlineCheckPassed) { 'Passed' } else { 'Failed' })" -ForegroundColor $(if ($OnlineCheckPassed) { 'Green' } else { 'Red' })
    }
    foreach ($E in $Errors) {
        Write-Host "  [ERROR] $E" -ForegroundColor Red
    }
    foreach ($W in $Warnings) {
        Write-Host "  [WARN]  $W" -ForegroundColor Yellow
    }
    Write-Host ""

    return [PSCustomObject]@{
        IsValid                = [bool]$IsValid
        AuthMode               = $Auth.AuthMode
        AuthSource             = $Auth.AuthSource
        CookiePath             = if ($Auth.AuthKind -eq "CookieFile") { $Auth.CookiePath } else { $null }
        Browser                = if ($Auth.AuthKind -eq "Browser") { $Auth.Browser } else { $null }
        BrowserProfile         = $Auth.BrowserProfile
        CookieExpiresInDays    = $CookieExpiresInDays
        HasSessionId           = $HasSessionId
        HasDsUserId            = $HasDsUserId
        HasCsrfToken           = $HasCsrfToken
        VenvGalleryDLPath      = $ToolStatus.VenvPath
        VenvGalleryDLVersion   = $ToolStatus.VenvVersion
        GlobalGalleryDLVersion = $ToolStatus.GlobalVersion
        OnlineChecked          = $OnlineChecked
        OnlineCheckPassed      = $OnlineCheckPassed
        Warnings               = @($Warnings)
        Errors                 = @($Errors)
    }
}
