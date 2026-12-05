function New-IGPassThruResult {
    <#
    .SYNOPSIS
        Constructs a consistent structured result object for Get-Instagram -PassThru.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding()]
    param(
        [string[]]$Targets = @(),
        [bool]$Success = $false,
        [int]$ExitCode = 0,
        [string]$ErrorCategory = "OK",
        [int]$Downloaded = 0,
        [int]$Skipped = 0,
        [int]$Simulated = 0,
        [object[]]$Results = @(),
        [string]$Output = $null,
        [string]$Archive = $null
    )

    return [PSCustomObject]@{
        Targets       = @($Targets)
        Success       = $Success
        ExitCode      = $ExitCode
        ErrorCategory = $ErrorCategory
        Downloaded    = $Downloaded
        Skipped       = $Skipped
        Simulated     = $Simulated
        Results       = @($Results)
        Output        = $Output
        Archive       = $Archive
    }
}

function Resolve-IGBrowserSpec {
    <#
    .SYNOPSIS
        Combines a browser name or '<browser>:<profile>' spec with an optional -BrowserProfile override.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$BrowserSpec,
        [string]$BrowserProfile
    )

    $TrimmedSpec = if ($BrowserSpec) { $BrowserSpec.Trim() } else { "" }
    if (-not $TrimmedSpec) {
        return $null
    }

    $TrimmedProfile = if ($BrowserProfile) { $BrowserProfile.Trim() } else { "" }
    if ($TrimmedSpec -match '^([^:]+):(.*)$') {
        $Base = $Matches[1].Trim().ToLowerInvariant()
        $ExistingProfile = $Matches[2].Trim()
        if ($TrimmedProfile) {
            return "$($Base):$TrimmedProfile"
        }
        if ($ExistingProfile) {
            return "$($Base):$ExistingProfile"
        }
        return $Base
    }

    $BaseBrowser = $TrimmedSpec.ToLowerInvariant()
    if ($TrimmedProfile) {
        return "$($BaseBrowser):$TrimmedProfile"
    }
    return $BaseBrowser
}

function Resolve-IGSessionKey {
    <#
    .SYNOPSIS
        Derives an isolated session identifier from Netscape cookies or browser specification.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$CookiesPath,
        [string]$BrowserSpec
    )

    if ($CookiesPath) {
        if (Test-Path $CookiesPath -PathType Leaf) {
            try {
                $Raw = Get-Content -Path $CookiesPath -Raw -Encoding UTF8 -ErrorAction Stop
                if ($Raw -match '(?m)^(?:#HttpOnly_)?\.?instagram\.com\t[^\t]*\t[^\t]*\t[^\t]*\t[^\t]*\tds_user_id\t(\d+)\s*$') {
                    return "uid:$($Matches[1])"
                }
            }
            catch {
                Write-Verbose "[Get-Instagram] Unable to parse ds_user_id from ${CookiesPath}: $_"
            }
        }
        return "cookies:$([System.IO.Path]::GetFileName($CookiesPath))"
    }

    if ($BrowserSpec) {
        return "browser:$($BrowserSpec.Trim().ToLowerInvariant())"
    }

    return "anonymous"
}

function Get-Instagram {
    <#
    .SYNOPSIS
        Specialist Instagram Archival & Media Downloader.

    .DESCRIPTION
        High-volume archiving of Instagram profiles, posts, reels, stories, and highlights.
        Powered by gallery-dl with SQLite archive deduplication (skips already downloaded files),
        anti-ban pacing, Safety cooldown enforcement, and seamless browser cookie extraction.

    .PARAMETER Target
        One or more Instagram usernames (e.g. 'cristiano', '@nasa') or profile/post URLs.
        Supports string arrays and pipeline input.

    .PARAMETER BatchFile
        Path to a text file containing Instagram accounts or URLs (one per line).
        Empty lines and comment lines (starting with '#') are skipped.

    .PARAMETER All
        Download everything: Posts (photos/videos), Reels, Stories, and Highlights.
        This is the default mode if no specific category switch is given.

    .PARAMETER Posts
        Download regular posts (photos, single videos, carousels).

    .PARAMETER Reels
        Download video reels.

    .PARAMETER Stories
        Download active user stories (requires session cookies).

    .PARAMETER Highlights
        Download story highlights (requires session cookies).

    .PARAMETER Tagged
        Download posts in which the user is tagged.

    .PARAMETER Output
        Destination root folder. Defaults to the configured InstagramPath (e.g., E:\IDM\IG).

    .PARAMETER Archive
        Path to SQLite archive file for deduplication. Defaults to E:\IDM\IG\.archive\gallery_dl_archive.sqlite.
        Previously downloaded items are permanently remembered and skipped on subsequent runs.

    .PARAMETER Cookies
        Explicit path to a Netscape-format cookies.txt file.

    .PARAMETER BrowserCookies
        Browser to extract logged-in cookies from (chrome, firefox, edge, brave, opera, vivaldi),
        optionally including a profile suffix ('firefox:ig-archive').
        Overrides the saved configuration for this run.

    .PARAMETER BrowserProfile
        Optional browser profile name combined with -BrowserCookies or configured InstagramBrowser
        as '<browser>:<profile>'.

    .PARAMETER SmartUpdate
        Enables incremental abort-after mode using -AbortAfter to stop after consecutive existing items.

    .PARAMETER AbortAfter
        Number of consecutive archived items before aborting when -SmartUpdate is active (default: 5).

    .PARAMETER MaxItems
        Maximum number of items to fetch (--range 1-N).

    .PARAMETER DryRun
        Simulates execution without creating directories, writing archive/history entries, or downloading files.

    .PARAMETER Metadata
        Writes JSON metadata alongside media files.

    .PARAMETER FastMode
        Uses shorter anti-ban pacing delays (overridden by -EmergencyMode).

    .PARAMETER Delay
        Polite cooldown in seconds between different accounts in batch (default: 3s).

    .PARAMETER NoSort
        Deprecated compatibility switch (ignored).

    .PARAMETER EmergencyMode
        Uses conservative anti-ban delays (overrides -FastMode).

    .PARAMETER Force
        Bypasses active Safety cooldown guardrails for Instagram.

    .PARAMETER PassThru
        Returns the execution result object.

    .PARAMETER Interactive
        Launches the interactive Instagram TUI dashboard (Start-IGTUI / ig-tui). Alias: -TUI.

    .EXAMPLE
        # Archive single account (all posts, reels, stories):
        ig "natgeo"

    .EXAMPLE
        # Archive multiple accounts at once:
        ig "nasa", "spacex", "esa"

    .EXAMPLE
        # Archive using a dedicated Firefox profile:
        ig "natgeo" -BrowserCookies firefox -BrowserProfile "ig-archive"

    .EXAMPLE
        # Pipeline archiving:
        Get-Content accounts.txt | ig -SmartUpdate
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(DefaultParameterSetName = "Direct")]
    [Alias("ig", "ig-archive")]
    param(
        [Parameter(ParameterSetName = "Direct", Position = 0, ValueFromPipeline = $true)]
        [string[]]$Target,

        [Parameter(ParameterSetName = "Batch")]
        [string]$BatchFile,

        # Content Types
        [switch]$All,
        [switch]$Posts,
        [switch]$Reels,
        [switch]$Stories,
        [switch]$Highlights,
        [switch]$Tagged,

        # Storage & Persistence
        [string]$Output,
        [string]$Archive,

        # Authentication
        [string]$Cookies,
        [string]$BrowserCookies,
        [string]$BrowserProfile,

        # Execution Controls
        [switch]$SmartUpdate,
        [int]$AbortAfter = 5,
        [int]$MaxItems,
        [switch]$DryRun,
        [switch]$Metadata,
        [switch]$FastMode,
        [double]$Delay = 3.0,

        # Compatibility & Safety switches
        [switch]$NoSort,
        [switch]$EmergencyMode,
        [switch]$Force,
        [switch]$Open,
        [switch]$PassThru,
        [string]$Preset,

        [Alias("TUI")]
        [switch]$Interactive
    )

    begin {
        if ($Preset -and (Get-Command -Name 'Resolve-DLPresetParameters' -ErrorAction SilentlyContinue)) {
            $PresetParams = Resolve-DLPresetParameters -PresetName $Preset -Engine "Instagram" -BoundParameters $PSBoundParameters
            foreach ($PKey in $PresetParams.Keys) {
                Set-Variable -Name $PKey -Value $PresetParams[$PKey] -Scope Local
            }
        }

        $AllTargets = [System.Collections.Generic.List[string]]::new()
        $BatchFileMissing = $false

        if ($NoSort) {
            Write-Verbose "[Get-Instagram] -NoSort is deprecated and ignored."
        }
        if ($Force) {
            Write-Verbose "[Get-Instagram] -Force specified."
        }

        # Load targets from batch file if provided
        if ($BatchFile) {
            if (-not (Test-Path $BatchFile)) {
                Write-Error "Batch file not found: $BatchFile"
                $global:LASTEXITCODE = 1
                $BatchFileMissing = $true
                return
            }
            Get-Content -Path $BatchFile -Encoding UTF8 | ForEach-Object {
                $Line = $_.Trim()
                if ($Line -and -not $Line.StartsWith("#")) {
                    $AllTargets.Add($Line)
                }
            }
        }
    }

    process {
        if ($BatchFileMissing) {
            return
        }
        if ($Target) {
            foreach ($T in $Target) {
                if ($T) {
                    $Trimmed = $T.Trim()
                    if ($Trimmed) {
                        $AllTargets.Add($Trimmed)
                    }
                }
            }
        }
    }

    end {
        if ($BatchFileMissing) {
            if ($PassThru) {
                return (New-IGPassThruResult -Success $false -ExitCode 1 -ErrorCategory "INPUT_ERROR")
            }
            return
        }

        if ($Interactive) {
            if ($AllTargets.Count -gt 1) {
                Write-Warning "Multiple targets passed to -Interactive; pre-selecting first target '$($AllTargets[0])'."
            }
            $TuiParams = @{}
            if ($AllTargets.Count -gt 0) { $TuiParams["Target"] = $AllTargets[0] }
            if ($Output) { $TuiParams["Output"] = $Output }
            if ($Archive) { $TuiParams["Archive"] = $Archive }
            if ($Cookies) { $TuiParams["Cookies"] = $Cookies }
            if ($BrowserCookies) { $TuiParams["BrowserCookies"] = $BrowserCookies }
            if ($BrowserProfile) { $TuiParams["BrowserProfile"] = $BrowserProfile }
            if ($DryRun) { $TuiParams["DryRun"] = $true }
            if ($PSBoundParameters.ContainsKey('SmartUpdate')) { $TuiParams["SmartUpdate"] = [bool]$SmartUpdate }
            if ($PSBoundParameters.ContainsKey('AbortAfter')) { $TuiParams["AbortAfter"] = $AbortAfter }
            Start-IGTUI @TuiParams
            return
        }

        if ($AllTargets.Count -eq 0) {
            Write-Host "No Instagram account or valid batch target specified." -ForegroundColor Yellow
            Write-Host "Usage: ig <username> [-Stories] [-Reels] [-BatchFile <file.txt>]" -ForegroundColor Gray
            if ($PassThru) {
                $global:LASTEXITCODE = 1
                return (New-IGPassThruResult -Success $false -ExitCode 1 -ErrorCategory "INPUT_ERROR")
            }
            return
        }

        # Resolve Output Path
        $DestDir = if ($Output) { $Output } else { Get-DLConfig -Key "InstagramPath" }
        if (-not $DestDir) { $DestDir = "E:\IDM\IG" }
        if (-not $DryRun -and -not (Test-Path $DestDir)) {
            try {
                New-Item -Path $DestDir -ItemType Directory -Force | Out-Null
            }
            catch {
                Write-Warning "Could not create directory at $($DestDir) - $_"
            }
        }

        # Pre-flight disk space guard (skip on -DryRun)
        if (-not $DryRun -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
            Assert-DLDiskSpace -Path $DestDir -Force:$Force
        }

        # Resolve Archive Path
        $ArchiveFile = if ($Archive) { $Archive } else { Get-DLConfig -Key "InstagramArchivePath" }
        if (-not $ArchiveFile) {
            $ArchiveFile = Join-Path $DestDir ".archive\gallery_dl_archive.sqlite"
        }

        # Canonical 5-tier Auth Precedence:
        # CLI -Cookies > CLI -BrowserCookies > Config InstagramCookiePath > Config InstagramBrowser > Anonymous
        $EffectiveCookies = $null
        $EffectiveBrowser = $null
        $IsAnonymous = $false

        if ($Cookies) {
            if (-not (Test-Path $Cookies -PathType Leaf)) {
                Write-Error "Cookies file not found: $Cookies"
                $global:LASTEXITCODE = 2
                if ($PassThru) {
                    return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 2 -ErrorCategory "COOKIE_ACCESS_ERROR" -Output $DestDir -Archive $ArchiveFile)
                }
                return
            }
            $EffectiveCookies = $Cookies
        }
        elseif ($BrowserCookies) {
            $EffectiveBrowser = Resolve-IGBrowserSpec -BrowserSpec $BrowserCookies -BrowserProfile $BrowserProfile
        }
        else {
            $ConfigCookie = Get-DLConfig -Key "InstagramCookiePath"
            $ConfigBrowser = Get-DLConfig -Key "InstagramBrowser"
            if ($ConfigCookie) {
                if (Test-Path $ConfigCookie -PathType Leaf) {
                    $EffectiveCookies = $ConfigCookie
                }
                else {
                    Write-Verbose "[Get-Instagram] Configured InstagramCookiePath not found: $ConfigCookie"
                }
            }
            if (-not $EffectiveCookies -and $ConfigBrowser) {
                $EffectiveBrowser = Resolve-IGBrowserSpec -BrowserSpec $ConfigBrowser -BrowserProfile $BrowserProfile
            }
            if (-not $EffectiveCookies -and -not $EffectiveBrowser) {
                if ($BrowserProfile) {
                    Write-Warning "-BrowserProfile '$BrowserProfile' ignored because no browser was specified via -BrowserCookies or config InstagramBrowser."
                }
                $IsAnonymous = $true
            }
        }

        $SessionKey = Resolve-IGSessionKey -CookiesPath $EffectiveCookies -BrowserSpec $EffectiveBrowser

        # Safety Pre-Check (override only when -Force is set)
        if (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue) {
            $Safety = Get-SafetyStatus -Platform "Instagram" -SessionKey $SessionKey
            if ($Safety -and $Safety.IsBlocked) {
                if ($Force) {
                    Write-Warning "Instagram safety cooldown ($($Safety.Status)) bypassed via -Force: $($Safety.Reason)"
                }
                else {
                    Write-Warning "Instagram safety block active ($($Safety.Status)): $($Safety.Reason). Recovery in: $($Safety.EstimatedRecovery). Use -Force to override."
                    $global:LASTEXITCODE = 3
                    if ($PassThru) {
                        return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 3 -ErrorCategory "SAFETY_BLOCKED" -Output $DestDir -Archive $ArchiveFile)
                    }
                    return
                }
            }
        }

        # Pre-Flight Cookie Freshness Gate on multi-target batch runs
        $IsBatchInvocation = ($AllTargets.Count -gt 1) -or ($PSCmdlet.ParameterSetName -eq "Batch")
        if ($IsBatchInvocation -and -not $DryRun -and -not $Force -and $EffectiveCookies) {
            $MinCookieCfg = Get-DLConfig -Key "InstagramMinCookieHours"
            $MinHours = if ($null -ne $MinCookieCfg) { [double]$MinCookieCfg } else { 48.0 }
            if ($MinHours -gt 0 -and (Get-Command Invoke-DLPython -ErrorAction SilentlyContinue)) {
                $InvariantGate = [System.Globalization.CultureInfo]::InvariantCulture
                $global:LASTEXITCODE = 0
                $RawGate = @(Invoke-DLPython -ArgumentList @(
                        "-m", "core.auth_check",
                        "--cookies", $EffectiveCookies,
                        "--min-cookie-hours", $MinHours.ToString($InvariantGate),
                        "--skip-binary-check",
                        "--json"
                    ))
                $GateJson = ($RawGate | ForEach-Object { if ($null -ne $_) { $_.ToString() } }) -join "`n"
                if (-not [string]::IsNullOrWhiteSpace($GateJson)) {
                    try {
                        $GateReport = $GateJson | ConvertFrom-Json -ErrorAction Stop
                        if ($null -ne $GateReport -and $GateReport.is_valid -eq $false) {
                            $GateErr = if ($GateReport.errors) { (@($GateReport.errors) -join "; ") } else { "Instagram sessionid cookie failed minimum freshness threshold (${MinHours}h)." }
                            Write-Error $GateErr
                            $global:LASTEXITCODE = 2
                            if ($PassThru) {
                                return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 2 -ErrorCategory "AUTH_REQUIRED" -Output $DestDir -Archive $ArchiveFile)
                            }
                            return
                        }
                    }
                    catch {
                        Write-Verbose "[Get-Instagram] Unable to parse core.auth_check output: $_"
                    }
                }
            }
        }

        # Daily & Session Quota Pre-Flight Guard
        $Quota = $null
        if (Get-Command Get-SafetyQuota -ErrorAction SilentlyContinue) {
            $Quota = Get-SafetyQuota -Platform "Instagram" -SessionKey $SessionKey
            if ($null -ne $Quota -and $Quota.IsExhausted -and -not $DryRun -and -not $Force) {
                Write-Warning "Instagram daily quota exhausted ($($Quota.Downloaded)/$($Quota.Limit)) for session '$SessionKey'. Resets at $($Quota.ResetAtUtc). Use -Force to override."
                $global:LASTEXITCODE = 3
                if ($PassThru) {
                    return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 3 -ErrorCategory "QUOTA_EXCEEDED" -Output $DestDir -Archive $ArchiveFile)
                }
                return
            }
        }

        $EffectiveMaxItems = $MaxItems
        if (-not $DryRun -and -not $Force) {
            $SessionCapCfg = Get-DLConfig -Key "InstagramSessionItemLimit"
            $SessionCap = if ($null -ne $SessionCapCfg -and [int]$SessionCapCfg -gt 0) { [int]$SessionCapCfg } else { 0 }
            $DailyRemaining = if ($null -ne $Quota -and $null -ne $Quota.Remaining) { [int]$Quota.Remaining } else { 0 }

            $QuotaCeiling = 0
            if ($SessionCap -gt 0 -and $DailyRemaining -gt 0) {
                $QuotaCeiling = [Math]::Min($SessionCap, $DailyRemaining)
            }
            elseif ($SessionCap -gt 0) {
                $QuotaCeiling = $SessionCap
            }
            elseif ($DailyRemaining -gt 0) {
                $QuotaCeiling = $DailyRemaining
            }

            if ($QuotaCeiling -gt 0) {
                if ($EffectiveMaxItems -gt 0) {
                    $EffectiveMaxItems = [Math]::Min($EffectiveMaxItems, $QuotaCeiling)
                }
                else {
                    $EffectiveMaxItems = $QuotaCeiling
                }
            }
        }

        if ($IsAnonymous) {
            Write-Warning "Running in Anonymous Mode (no cookies/browser session)."
            if ($Stories -or $Highlights) {
                Write-Error "Stories and Highlights require authenticated cookies or browser session."
                $global:LASTEXITCODE = 2
                if ($PassThru) {
                    return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 2 -ErrorCategory "AUTH_REQUIRED" -Output $DestDir -Archive $ArchiveFile)
                }
                return
            }
        }

        # Build base option arguments (targets and --max-items attached per batch/run)
        $BasePyArgs = [System.Collections.Generic.List[string]]::new()

        # Content Types
        if ($All) { $BasePyArgs.Add("--all") }
        if ($Posts) { $BasePyArgs.Add("--posts") }
        if ($Reels) { $BasePyArgs.Add("--reels") }
        if ($Stories) { $BasePyArgs.Add("--stories") }
        if ($Highlights) { $BasePyArgs.Add("--highlights") }
        if ($Tagged) { $BasePyArgs.Add("--tagged") }

        # Path options
        if ($DestDir) {
            $BasePyArgs.Add("--output")
            $BasePyArgs.Add($DestDir)
        }
        if ($ArchiveFile) {
            $BasePyArgs.Add("--archive")
            $BasePyArgs.Add($ArchiveFile)
        }

        # Auth options
        if ($EffectiveCookies) {
            $BasePyArgs.Add("--cookies")
            $BasePyArgs.Add($EffectiveCookies)
        }
        elseif ($EffectiveBrowser) {
            $BasePyArgs.Add("--browser-cookies")
            $BasePyArgs.Add($EffectiveBrowser)
        }
        elseif ($IsAnonymous) {
            $BasePyArgs.Add("--anonymous")
        }

        # Behavior options
        $Invariant = [System.Globalization.CultureInfo]::InvariantCulture
        if ($SmartUpdate) { $BasePyArgs.Add("--smart-update") }
        if ($AbortAfter -ge 0) {
            $BasePyArgs.Add("--abort-after")
            $BasePyArgs.Add($AbortAfter.ToString($Invariant))
        }
        if ($DryRun) { $BasePyArgs.Add("--dry-run") }
        if ($Metadata) { $BasePyArgs.Add("--metadata") }
        if ($VerbosePreference -ne 'SilentlyContinue') { $BasePyArgs.Add("--verbose") }

        if ($EmergencyMode) {
            if ($FastMode) {
                Write-Warning "Both -EmergencyMode and -FastMode specified; -EmergencyMode takes precedence."
            }
            $BasePyArgs.Add("--emergency-mode")
        }
        elseif ($FastMode) {
            $BasePyArgs.Add("--fast-mode")
        }

        if ($Delay -ne 3.0) {
            $BasePyArgs.Add("--delay")
            $BasePyArgs.Add($Delay.ToString($Invariant))
        }

        $ExitCode = 0
        $SummaryCategory = "OK"
        $TotalDownloaded = 0
        $TotalSkipped = 0
        $TotalSimulated = 0
        $AccountsList = [System.Collections.Generic.List[object]]::new()

        # Run single batch when 1 target or DryRun; iterate targets with jitter when >1 live targets
        $TargetChunks = if ($AllTargets.Count -gt 1 -and -not $DryRun) {
            @($AllTargets | ForEach-Object { ,@($_) })
        }
        else {
            @(,@($AllTargets.ToArray()))
        }

        $MinJitterCfg = Get-DLConfig -Key "InstagramAccountDelayMin"
        $MaxJitterCfg = Get-DLConfig -Key "InstagramAccountDelayMax"
        $MinJitter = if ($null -ne $MinJitterCfg) { [double]$MinJitterCfg } else { 15.0 }
        $MaxJitter = if ($null -ne $MaxJitterCfg) { [double]$MaxJitterCfg } else { 45.0 }

        for ($ChunkIdx = 0; $ChunkIdx -lt $TargetChunks.Count; $ChunkIdx++) {
            $ChunkTargets = @($TargetChunks[$ChunkIdx])
            $PyArgs = [System.Collections.Generic.List[string]]::new()
            $PyArgs.Add("main.py")
            foreach ($T in $ChunkTargets) {
                $PyArgs.Add($T)
            }
            $PyArgs.AddRange($BasePyArgs.ToArray())

            $ChunkMax = $EffectiveMaxItems
            if ($EffectiveMaxItems -gt 0 -and $TargetChunks.Count -gt 1) {
                $ChunkMax = [Math]::Max(0, $EffectiveMaxItems - $TotalDownloaded)
                if ($ChunkMax -le 0) {
                    $ExitCode = 3
                    $SummaryCategory = "QUOTA_EXCEEDED"
                    $global:LASTEXITCODE = 3
                    break
                }
            }
            if ($ChunkMax -gt 0) {
                $PyArgs.Add("--max-items")
                $PyArgs.Add($ChunkMax.ToString($Invariant))
            }

            $TempJson = New-DLTempJsonPath -Prefix "ig"
            $PyArgs.Add("--json-file")
            $PyArgs.Add($TempJson)

            try {
                Write-Verbose "[Get-Instagram] Executing with $($ChunkTargets.Count) target(s)"
                $global:LASTEXITCODE = 0
                Invoke-DLPython -ArgumentList $PyArgs.ToArray() | Out-Host

                $RunExit = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
                $RunCategory = "OK"

                $Summary = $null
                if (Test-Path $TempJson) {
                    $RawJson = Get-Content -Path $TempJson -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                    if (-not [string]::IsNullOrWhiteSpace($RawJson)) {
                        try {
                            $Summary = $RawJson | ConvertFrom-Json -ErrorAction Stop
                        }
                        catch {
                            Write-Verbose "[Get-Instagram] Failed to parse JSON IPC output: $_"
                        }
                    }
                }

                if ($null -ne $Summary) {
                    if ($null -ne $Summary.exit_code) {
                        $RunExit = [int]$Summary.exit_code
                        $global:LASTEXITCODE = $RunExit
                    }
                    if ($Summary.error_category) {
                        $RunCategory = [string]$Summary.error_category
                    }
                    if ($null -ne $Summary.accounts) {
                        foreach ($AcctItem in @($Summary.accounts)) {
                            $AccountsList.Add($AcctItem)
                        }
                    }
                    if ($null -ne $Summary.totals) {
                        if ($null -ne $Summary.totals.downloaded) { $TotalDownloaded += [int]$Summary.totals.downloaded }
                        if ($null -ne $Summary.totals.skipped) { $TotalSkipped += [int]$Summary.totals.skipped }
                        if ($null -ne $Summary.totals.simulated) { $TotalSimulated += [int]$Summary.totals.simulated }
                    }
                }
                else {
                    $RunCategory = switch ($RunExit) {
                        3 { "RATE_LIMITED" }
                        2 { "AUTH_REQUIRED" }
                        0 { "OK" }
                        default { "EXECUTION_ERROR" }
                    }
                }

                $ExitCode = $RunExit
                $SummaryCategory = $RunCategory
            }
            finally {
                if ($TempJson -and (Test-Path $TempJson)) {
                    Remove-Item -Path $TempJson -Force -ErrorAction SilentlyContinue
                }
            }

            if ($ExitCode -ne 0) {
                break
            }

            if ($ChunkIdx -lt ($TargetChunks.Count - 1) -and -not $DryRun) {
                $JitterSec = if (Get-Command Get-IGJitterDelay -ErrorAction SilentlyContinue) {
                    Get-IGJitterDelay -MinSeconds $MinJitter -MaxSeconds $MaxJitter
                }
                else {
                    $MinJitter
                }
                if ($JitterSec -gt 0) {
                    Start-Sleep -Milliseconds ([int][Math]::Round($JitterSec * 1000))
                }
            }
        }

        $Accounts = @($AccountsList.ToArray())

        # Record Daily Quota Usage (non-DryRun downloads)
        if (-not $DryRun -and $TotalDownloaded -gt 0 -and (Get-Command Add-SafetyQuotaUsage -ErrorAction SilentlyContinue)) {
            Add-SafetyQuotaUsage -Platform "Instagram" -SessionKey $SessionKey -Count $TotalDownloaded
        }

        # Record Safety Strike on HTTP 429 / Rate Limit (Exit Code 3)
        if ($ExitCode -eq 3 -and $SummaryCategory -ne "QUOTA_EXCEEDED" -and (Get-Command New-SafetyStrike -ErrorAction SilentlyContinue)) {
            New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -SessionKey $SessionKey -Reason "Rate limited during Get-Instagram ($SummaryCategory)"
        }

        if ($Open -and -not $DryRun -and $ExitCode -eq 0 -and $DestDir) {
            try {
                $ResolvedBase = [System.IO.Path]::GetFullPath($DestDir).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
                $OpenTarget = [System.IO.Path]::GetFullPath($DestDir)
                if ($AllTargets.Count -eq 1) {
                    $SingleName = ($AllTargets[0] -replace '^@', '' -replace '^https?://(?:www\.)?instagram\.com/', '').Trim('/')
                    if ($SingleName -and $SingleName -notmatch '[/\\:*?"<>|]') {
                        $CandidateDir = [System.IO.Path]::GetFullPath((Join-Path $DestDir $SingleName))
                        $NormalizedCandidate = $CandidateDir.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
                        if ($NormalizedCandidate.StartsWith($ResolvedBase, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $CandidateDir -PathType Container)) {
                            $OpenTarget = $CandidateDir
                        }
                    }
                }
                if (Test-Path -LiteralPath $OpenTarget -PathType Container) {
                    Start-Process explorer.exe -ArgumentList $OpenTarget
                }
            }
            catch {
                Write-Warning "[Get-Instagram] Failed to open destination folder: $_"
            }
        }

        if ($PassThru) {
            return (New-IGPassThruResult `
                    -Targets $AllTargets.ToArray() `
                    -Success ($ExitCode -eq 0) `
                    -ExitCode $ExitCode `
                    -ErrorCategory $SummaryCategory `
                    -Downloaded $TotalDownloaded `
                    -Skipped $TotalSkipped `
                    -Simulated $TotalSimulated `
                    -Results @($Accounts) `
                    -Output $DestDir `
                    -Archive $ArchiveFile)
        }
    }
}
