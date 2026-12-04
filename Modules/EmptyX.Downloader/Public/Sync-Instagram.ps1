function Sync-Instagram {
    <#
    .SYNOPSIS
        Synchronizes declared Instagram watchlist accounts with per-account schedules and settings.

    .DESCRIPTION
        Queries core/watchlist.py (ig_watchlist.json) to filter enabled accounts by tag
        and staleness threshold, enforces Instagram Safety cooldowns, executes Get-Instagram
        for each matched account with its configured content types and pacing, and records
        last_synced_at only for successful non-DryRun runs. Stops gracefully on auth (exit 2)
        or rate-limit (exit 3) failures.

    .PARAMETER Tag
        Filter enabled watchlist accounts matching one or more tags.

    .PARAMETER OnlyStaleHours
        Sync only accounts never synced or whose last_synced_at is at least this many hours old.

    .PARAMETER DryRun
        Forward -DryRun to Get-Instagram without updating last_synced_at.

    .PARAMETER EmergencyMode
        Forward -EmergencyMode pacing to Get-Instagram.

    .PARAMETER Force
        Bypass active Instagram Safety cooldown checks and forward -Force to Get-Instagram.

    .PARAMETER IncludeErrored
        Include accounts marked with terminal error categories (PRIVATE_ACCOUNT, NOT_FOUND)
        instead of auto-skipping them.

    .PARAMETER Path
        Path to ig_watchlist.json (defaults to %APPDATA%\EmptyX\Downloader\ig_watchlist.json).

    .PARAMETER PassThru
        Return a structured batch summary object.

    .EXAMPLE
        Sync-Instagram -Tag daily -OnlyStaleHours 12

    .EXAMPLE
        ig-sync -DryRun -PassThru
    #>
    [CmdletBinding()]
    [Alias("ig-sync")]
    param(
        [string[]]$Tag,

        [int]$OnlyStaleHours,

        [switch]$DryRun,

        [switch]$EmergencyMode,

        [switch]$Force,

        [switch]$IncludeErrored,

        [string]$Path = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "ig_watchlist.json"),

        [switch]$PassThru
    )

    $EffectiveCookies = $null
    $EffectiveBrowser = $null
    if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) {
        $CfgCookie = Get-DLConfig -Key "InstagramCookiePath"
        $CfgBrowser = Get-DLConfig -Key "InstagramBrowser"
        if ($CfgCookie -and (Test-Path $CfgCookie -PathType Leaf)) {
            $EffectiveCookies = $CfgCookie
        }
        elseif ($CfgBrowser) {
            $EffectiveBrowser = $CfgBrowser.Trim().ToLowerInvariant()
        }
    }

    $SessionKey = "anonymous"
    if ($EffectiveCookies) {
        $SessionKey = "cookies:$([System.IO.Path]::GetFileName($EffectiveCookies))"
        try {
            $RawCookies = Get-Content -Path $EffectiveCookies -Raw -Encoding UTF8 -ErrorAction Stop
            if ($RawCookies -match '(?m)^(?:#HttpOnly_)?\.?instagram\.com\t[^\t]*\t[^\t]*\t[^\t]*\t[^\t]*\tds_user_id\t(\d+)\s*$') {
                $SessionKey = "uid:$($Matches[1])"
            }
        }
        catch {
            Write-Verbose "[Sync-Instagram] Unable to inspect ds_user_id in ${EffectiveCookies}: $_"
        }
    }
    elseif ($EffectiveBrowser) {
        $SessionKey = "browser:$EffectiveBrowser"
    }

    if (-not $Force -and (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue)) {
        $Safety = Get-SafetyStatus -Platform "Instagram" -SessionKey $SessionKey
        if ($Safety.IsBlocked) {
            Write-Warning "Sync-Instagram blocked by active Instagram safety cooldown ($($Safety.Status): $($Safety.Reason)). Use -Force to override."
            Write-Error "Execution blocked by Instagram safety system."
            $global:LASTEXITCODE = 3
            if ($PassThru) {
                return [PSCustomObject]@{
                    Success        = $false
                    ExitCode       = 3
                    ErrorCategory  = "SAFETY_BLOCKED"
                    WatchlistPath  = $Path
                    MatchedCount        = 0
                    ProcessedCount      = 0
                    SucceededCount      = 0
                    FailedCount         = 0
                    SkippedErroredCount = 0
                    StoppedEarly        = $true
                    StopReason     = $Safety.Reason
                    DryRun         = [bool]$DryRun
                    Results        = @()
                }
            }
            return
        }
    }

    if (-not $DryRun -and -not $Force -and $EffectiveCookies) {
        $MinHoursCfg = if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramMinCookieHours" } else { $null }
        $MinHours = if ($null -ne $MinHoursCfg) { [double]$MinHoursCfg } else { 48.0 }
        if ($MinHours -gt 0 -and (Get-Command Invoke-DLPython -ErrorAction SilentlyContinue)) {
            $InvariantGate = [System.Globalization.CultureInfo]::InvariantCulture
            $global:LASTEXITCODE = 0
            $RawAuth = @(Invoke-DLPython -ArgumentList @(
                    "-m", "core.auth_check",
                    "--cookies", $EffectiveCookies,
                    "--min-cookie-hours", $MinHours.ToString($InvariantGate),
                    "--skip-binary-check",
                    "--json"
                ))
            $AuthJson = ($RawAuth | ForEach-Object { if ($null -ne $_) { $_.ToString() } }) -join "`n"
            if (-not [string]::IsNullOrWhiteSpace($AuthJson)) {
                try {
                    $AuthReport = $AuthJson | ConvertFrom-Json -ErrorAction Stop
                    if ($null -ne $AuthReport -and $AuthReport.is_valid -eq $false) {
                        $AuthErr = if ($AuthReport.errors) { (@($AuthReport.errors) -join "; ") } else { "Instagram sessionid cookie failed minimum freshness threshold (${MinHours}h)." }
                        Write-Error $AuthErr
                        $global:LASTEXITCODE = 2
                        if ($PassThru) {
                            return [PSCustomObject]@{
                                Success        = $false
                                ExitCode       = 2
                                ErrorCategory  = "AUTH_REQUIRED"
                                WatchlistPath  = $Path
                                MatchedCount        = 0
                                ProcessedCount      = 0
                                SucceededCount      = 0
                                FailedCount         = 0
                                SkippedErroredCount = 0
                                StoppedEarly        = $true
                                StopReason     = $AuthErr
                                DryRun         = [bool]$DryRun
                                Results        = @()
                            }
                        }
                        return
                    }
                }
                catch {
                    Write-Verbose "[Sync-Instagram] Unable to parse core.auth_check output: $_"
                }
            }
        }
    }

    $SelectArgs = [System.Collections.Generic.List[string]]::new()
    $SelectArgs.AddRange([string[]]@("-m", "core.watchlist", "select", "--path", $Path))
    if ($Tag -and $Tag.Count -gt 0) {
        $SelectArgs.Add("--tags")
        $SelectArgs.Add(($Tag -join ","))
    }
    if ($PSBoundParameters.ContainsKey('OnlyStaleHours')) {
        $SelectArgs.Add("--only-stale-hours")
        $SelectArgs.Add($OnlyStaleHours.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    }
    if ($IncludeErrored) {
        $SelectArgs.Add("--include-errored")
    }

    $global:LASTEXITCODE = 0
    $RawSelect = @(Invoke-DLPython -ArgumentList $SelectArgs.ToArray())
    $SelectExit = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
    $SelectJson = ($RawSelect | ForEach-Object { if ($null -ne $_) { $_.ToString() } }) -join "`n"

    if ($SelectExit -ne 0 -or [string]::IsNullOrWhiteSpace($SelectJson)) {
        $ErrExit = if ($SelectExit -ne 0) { $SelectExit } else { 1 }
        Write-Error "Failed to load watchlist from '$Path' via core.watchlist (exit $ErrExit)."
        $global:LASTEXITCODE = $ErrExit
        if ($PassThru) {
            return [PSCustomObject]@{
                Success        = $false
                ExitCode       = $ErrExit
                ErrorCategory  = "WATCHLIST_ERROR"
                WatchlistPath  = $Path
                MatchedCount        = 0
                ProcessedCount      = 0
                SucceededCount      = 0
                FailedCount         = 0
                SkippedErroredCount = 0
                StoppedEarly        = $true
                StopReason     = "core.watchlist select failed"
                DryRun         = [bool]$DryRun
                Results        = @()
            }
        }
        return
    }

    try {
        $Selection = $SelectJson | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        Write-Error "Failed to parse core.watchlist JSON output: $($_.Exception.Message)"
        $global:LASTEXITCODE = 1
        if ($PassThru) {
            return [PSCustomObject]@{
                Success        = $false
                ExitCode       = 1
                ErrorCategory  = "WATCHLIST_PARSE_ERROR"
                WatchlistPath  = $Path
                MatchedCount        = 0
                ProcessedCount      = 0
                SucceededCount      = 0
                FailedCount         = 0
                SkippedErroredCount = 0
                StoppedEarly        = $true
                StopReason     = $_.Exception.Message
                DryRun         = [bool]$DryRun
                Results        = @()
            }
        }
        return
    }

    $Accounts = @()
    if ($null -ne $Selection.accounts) {
        $Accounts = @($Selection.accounts)
    }
    $SkippedErroredCount = if ($null -ne $Selection.skipped_errored_count) { [int]$Selection.skipped_errored_count } else { 0 }
    if ($SkippedErroredCount -gt 0 -and -not $IncludeErrored) {
        Write-Verbose "[Sync-Instagram] Auto-skipped $SkippedErroredCount terminal-errored account(s). Use -IncludeErrored to retry."
    }

    if (-not $DryRun -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
        $DiskTarget = if (-not [string]::IsNullOrWhiteSpace($Output)) { $Output } else { Get-DLConfig -Key "InstagramPath" }
        if ($DiskTarget) { Assert-DLDiskSpace -Path $DiskTarget -Force:$Force }
    }
    $SyncStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    if ($Accounts.Count -eq 0) {
        if ($Selection.exists -eq $false) {
            Write-Warning "Instagram watchlist not found at '$Path'."
        }
        else {
            Write-Warning "No enabled Instagram watchlist accounts matched filter criteria."
        }
        $global:LASTEXITCODE = 0
        if ($PassThru) {
            return [PSCustomObject]@{
                Success             = $true
                ExitCode            = 0
                ErrorCategory       = "OK"
                WatchlistPath       = $Path
                MatchedCount        = 0
                ProcessedCount      = 0
                SucceededCount      = 0
                FailedCount         = 0
                SkippedErroredCount = $SkippedErroredCount
                StoppedEarly        = $false
                StopReason          = $null
                DryRun              = [bool]$DryRun
                Results             = @()
            }
        }
        return
    }

    $Results = [System.Collections.Generic.List[object]]::new()
    $ProcessedCount = 0
    $SucceededCount = 0
    $FailedCount = 0
    $StoppedEarly = $false
    $StopReason = $null
    $LastFailureCode = 0

    $MinDelayCfg = if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramAccountDelayMin" } else { $null }
    $MaxDelayCfg = if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) { Get-DLConfig -Key "InstagramAccountDelayMax" } else { $null }
    $MinInterDelay = if ($null -ne $MinDelayCfg) { [double]$MinDelayCfg } else { 15.0 }
    $MaxInterDelay = if ($null -ne $MaxDelayCfg) { [double]$MaxDelayCfg } else { 45.0 }

    foreach ($Account in $Accounts) {
        $Username = [string]$Account.username
        if ([string]::IsNullOrWhiteSpace($Username)) { continue }

        if (-not $DryRun -and -not $Force -and (Get-Command Get-SafetyQuota -ErrorAction SilentlyContinue)) {
            $CurrentQuota = Get-SafetyQuota -Platform "Instagram" -SessionKey $SessionKey
            if ($null -ne $CurrentQuota -and $CurrentQuota.IsExhausted) {
                $StoppedEarly = $true
                $StopReason = "Daily Instagram quota exhausted ($($CurrentQuota.Downloaded)/$($CurrentQuota.Limit)) for session '$SessionKey'"
                $LastFailureCode = 3
                Write-Warning "Stopping Sync-Instagram batch early before '$Username': $StopReason"
                break
            }
        }

        if ($ProcessedCount -gt 0 -and -not $DryRun) {
            $JitterSec = if (Get-Command Get-IGJitterDelay -ErrorAction SilentlyContinue) {
                Get-IGJitterDelay -MinSeconds $MinInterDelay -MaxSeconds $MaxInterDelay
            }
            else {
                $MinInterDelay
            }
            if ($JitterSec -gt 0) {
                Start-Sleep -Milliseconds ([int][Math]::Round($JitterSec * 1000))
            }
        }

        $IgParams = @{
            Target   = @($Username)
            PassThru = $true
        }

        if ($null -ne $Account.content_types) {
            foreach ($TypeName in @($Account.content_types)) {
                switch (([string]$TypeName).Trim().ToLowerInvariant()) {
                    "all"        { $IgParams["All"] = $true }
                    "posts"      { $IgParams["Posts"] = $true }
                    "reels"      { $IgParams["Reels"] = $true }
                    "stories"    { $IgParams["Stories"] = $true }
                    "highlights" { $IgParams["Highlights"] = $true }
                    "tagged"     { $IgParams["Tagged"] = $true }
                }
            }
        }

        if ($null -ne $Account.smart_update) {
            $IgParams["SmartUpdate"] = [bool]$Account.smart_update
        }
        if ($null -ne $Account.account_delay) {
            $IgParams["Delay"] = [double]$Account.account_delay
        }
        if ($DryRun) { $IgParams["DryRun"] = $true }
        if ($EmergencyMode) { $IgParams["EmergencyMode"] = $true }
        if ($Force) { $IgParams["Force"] = $true }

        $ProcessedCount++
        $global:LASTEXITCODE = 0
        $AcctRes = Get-Instagram @IgParams
        $AcctExit = if ($null -ne $AcctRes -and $null -ne $AcctRes.ExitCode) {
            [int]$AcctRes.ExitCode
        }
        elseif ($null -ne $LASTEXITCODE) {
            [int]$LASTEXITCODE
        }
        else {
            0
        }
        $AcctSuccess = ($null -ne $AcctRes -and $AcctRes.Success -eq $true)
        if ($null -ne $AcctRes) {
            $Results.Add($AcctRes)
        }

        if ($AcctSuccess) {
            $SucceededCount++
            if (-not $DryRun) {
                $MarkArgs = [System.Collections.Generic.List[string]]::new()
                $MarkArgs.AddRange([string[]]@("-m", "core.watchlist", "mark-synced", "--path", $Path, "--username", $Username))

                $ResolvedUid = $null
                if ($null -ne $AcctRes.Results -and @($AcctRes.Results).Count -gt 0 -and $AcctRes.Results[0].user_id) {
                    $ResolvedUid = [string]$AcctRes.Results[0].user_id
                }
                elseif ($Account.user_id) {
                    $ResolvedUid = [string]$Account.user_id
                }
                if (-not [string]::IsNullOrWhiteSpace($ResolvedUid)) {
                    $MarkArgs.Add("--user-id")
                    $MarkArgs.Add($ResolvedUid)
                }

                $global:LASTEXITCODE = 0
                $null = Invoke-DLPython -ArgumentList $MarkArgs.ToArray()
                if ($LASTEXITCODE -ne 0) {
                    Write-Warning "Synced '$Username', but failed to update last_synced_at in '$Path'."
                }
            }
        }
        else {
            $FailedCount++
            $LastFailureCode = if ($AcctExit -ne 0) { $AcctExit } else { 1 }
            $AcctCategory = if ($null -ne $AcctRes -and $AcctRes.ErrorCategory) {
                [string]$AcctRes.ErrorCategory
            }
            elseif ($AcctExit -eq 3) {
                "RATE_LIMITED"
            }
            elseif ($AcctExit -eq 2) {
                "AUTH_REQUIRED"
            }
            else {
                "EXECUTION_ERROR"
            }

            if (-not $DryRun) {
                $MarkFailArgs = @(
                    "-m", "core.watchlist", "mark-failed",
                    "--path", $Path,
                    "--username", $Username,
                    "--error-category", $AcctCategory
                )
                $global:LASTEXITCODE = 0
                $null = Invoke-DLPython -ArgumentList $MarkFailArgs
                if ($LASTEXITCODE -ne 0) {
                    Write-Warning "Failed recording failure state ($AcctCategory) for '$Username' in '$Path'."
                }
            }

            $ShouldStopEarly = ($AcctExit -eq 3) -or ($AcctExit -eq 2 -and $AcctCategory -ne "PRIVATE_ACCOUNT")
            if ($ShouldStopEarly) {
                $StoppedEarly = $true
                $StopReason = if ($AcctExit -eq 3) { "Rate limited (exit code 3)" } else { "Authentication required (exit code 2)" }
                Write-Warning "Stopping Sync-Instagram batch early after '$Username': $StopReason"
                break
            }
        }
    }

    $SyncStopwatch.Stop()
    $FinalExit = if ($StoppedEarly -or $FailedCount -gt 0) { $LastFailureCode } else { 0 }
    $global:LASTEXITCODE = $FinalExit

    $SumDownloaded = 0
    $SumSkipped = 0
    foreach ($R in $Results) {
        if ($R -and $R.PSObject.Properties['Downloaded'] -and $null -ne $R.Downloaded) { $SumDownloaded += [int]$R.Downloaded }
        if ($R -and $R.PSObject.Properties['Skipped'] -and $null -ne $R.Skipped) { $SumSkipped += [int]$R.Skipped }
    }
    if (Get-Command -Name 'Publish-EXEvent' -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "DLBatchCompleted" -Data @{
            Source     = "Sync-Instagram"
            Downloaded = $SumDownloaded
            Skipped    = $SumSkipped
            Failed     = $FailedCount
            DurationMs = [int]$SyncStopwatch.ElapsedMilliseconds
        }
    }

    if ($PassThru) {
        return [PSCustomObject]@{
            Success             = ($FinalExit -eq 0)
            ExitCode            = $FinalExit
            ErrorCategory       = if ($FinalExit -eq 3 -and $StopReason -match 'quota') { "QUOTA_EXCEEDED" } elseif ($FinalExit -eq 3) { "RATE_LIMITED" } elseif ($FinalExit -eq 2 -and $StoppedEarly) { "AUTH_REQUIRED" } elseif ($FinalExit -ne 0) { "PARTIAL_FAILURE" } else { "OK" }
            WatchlistPath       = $Path
            MatchedCount        = $Accounts.Count
            ProcessedCount      = $ProcessedCount
            SucceededCount      = $SucceededCount
            FailedCount         = $FailedCount
            SkippedErroredCount = $SkippedErroredCount
            StoppedEarly        = $StoppedEarly
            StopReason          = $StopReason
            DryRun              = [bool]$DryRun
            Results             = @($Results.ToArray())
        }
    }
}
