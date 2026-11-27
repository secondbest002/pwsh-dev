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
        [switch]$PassThru
    )

    begin {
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

        if ($AllTargets.Count -eq 0) {
            Write-Host "No Instagram account or valid batch target specified." -ForegroundColor Yellow
            Write-Host "Usage: ig <username> [-Stories] [-Reels] [-BatchFile <file.txt>]" -ForegroundColor Gray
            if ($PassThru) {
                $global:LASTEXITCODE = 1
                return (New-IGPassThruResult -Success $false -ExitCode 1 -ErrorCategory "INPUT_ERROR")
            }
            return
        }

        # Safety Pre-Check (override only when -Force is set)
        if (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue) {
            $Safety = Get-SafetyStatus -Platform "Instagram"
            if ($Safety -and $Safety.IsBlocked) {
                if ($Force) {
                    Write-Warning "Instagram safety cooldown ($($Safety.Status)) bypassed via -Force: $($Safety.Reason)"
                }
                else {
                    Write-Warning "Instagram safety block active ($($Safety.Status)): $($Safety.Reason). Recovery in: $($Safety.EstimatedRecovery). Use -Force to override."
                    $global:LASTEXITCODE = 3
                    if ($PassThru) {
                        return (New-IGPassThruResult -Targets $AllTargets.ToArray() -Success $false -ExitCode 3 -ErrorCategory "SAFETY_BLOCKED")
                    }
                    return
                }
            }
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

        # Build Arguments for Python Core
        $PyArgs = [System.Collections.Generic.List[string]]::new()
        $PyArgs.Add("main.py")

        foreach ($T in $AllTargets) {
            $PyArgs.Add($T)
        }

        # Content Types
        if ($All) { $PyArgs.Add("--all") }
        if ($Posts) { $PyArgs.Add("--posts") }
        if ($Reels) { $PyArgs.Add("--reels") }
        if ($Stories) { $PyArgs.Add("--stories") }
        if ($Highlights) { $PyArgs.Add("--highlights") }
        if ($Tagged) { $PyArgs.Add("--tagged") }

        # Path options
        if ($DestDir) {
            $PyArgs.Add("--output")
            $PyArgs.Add($DestDir)
        }
        if ($ArchiveFile) {
            $PyArgs.Add("--archive")
            $PyArgs.Add($ArchiveFile)
        }

        # Auth options
        if ($EffectiveCookies) {
            $PyArgs.Add("--cookies")
            $PyArgs.Add($EffectiveCookies)
        }
        elseif ($EffectiveBrowser) {
            $PyArgs.Add("--browser-cookies")
            $PyArgs.Add($EffectiveBrowser)
        }
        elseif ($IsAnonymous) {
            $PyArgs.Add("--anonymous")
        }

        # Behavior options
        $Invariant = [System.Globalization.CultureInfo]::InvariantCulture
        if ($SmartUpdate) { $PyArgs.Add("--smart-update") }
        if ($AbortAfter -ge 0) {
            $PyArgs.Add("--abort-after")
            $PyArgs.Add($AbortAfter.ToString($Invariant))
        }
        if ($MaxItems -gt 0) {
            $PyArgs.Add("--max-items")
            $PyArgs.Add($MaxItems.ToString($Invariant))
        }
        if ($DryRun) { $PyArgs.Add("--dry-run") }
        if ($Metadata) { $PyArgs.Add("--metadata") }
        if ($VerbosePreference -ne 'SilentlyContinue') { $PyArgs.Add("--verbose") }

        if ($EmergencyMode) {
            if ($FastMode) {
                Write-Warning "Both -EmergencyMode and -FastMode specified; -EmergencyMode takes precedence."
            }
            $PyArgs.Add("--emergency-mode")
        }
        elseif ($FastMode) {
            $PyArgs.Add("--fast-mode")
        }

        if ($Delay -ne 3.0) {
            $PyArgs.Add("--delay")
            $PyArgs.Add($Delay.ToString($Invariant))
        }

        $TempJson = [System.IO.Path]::GetTempFileName()
        $PyArgs.Add("--json-file")
        $PyArgs.Add($TempJson)

        $ExitCode = 0
        $SummaryCategory = "OK"
        $TotalDownloaded = 0
        $TotalSkipped = 0
        $TotalSimulated = 0
        $Accounts = @()

        try {
            Write-Verbose "[Get-Instagram] Executing with $($AllTargets.Count) target(s)"
            $global:LASTEXITCODE = 0
            Invoke-DLPython -ArgumentList $PyArgs.ToArray() | Out-Host

            $ExitCode = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }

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
                    $ExitCode = [int]$Summary.exit_code
                    $global:LASTEXITCODE = $ExitCode
                }
                if ($Summary.error_category) {
                    $SummaryCategory = [string]$Summary.error_category
                }
                if ($null -ne $Summary.accounts) {
                    $Accounts = @($Summary.accounts)
                }
                if ($null -ne $Summary.totals) {
                    if ($null -ne $Summary.totals.downloaded) { $TotalDownloaded = [int]$Summary.totals.downloaded }
                    if ($null -ne $Summary.totals.skipped) { $TotalSkipped = [int]$Summary.totals.skipped }
                    if ($null -ne $Summary.totals.simulated) { $TotalSimulated = [int]$Summary.totals.simulated }
                }
            }
            else {
                $SummaryCategory = switch ($ExitCode) {
                    3 { "RATE_LIMITED" }
                    2 { "AUTH_REQUIRED" }
                    0 { "OK" }
                    default { "EXECUTION_ERROR" }
                }
            }
        }
        finally {
            if ($TempJson -and (Test-Path $TempJson)) {
                Remove-Item -Path $TempJson -Force -ErrorAction SilentlyContinue
            }
        }

        # Record Safety Strike on HTTP 429 / Rate Limit (Exit Code 3)
        if ($ExitCode -eq 3 -and (Get-Command New-SafetyStrike -ErrorAction SilentlyContinue)) {
            New-SafetyStrike -Platform "Instagram" -Type "VelocityLimit" -Reason "Rate limited during Get-Instagram ($SummaryCategory)"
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
