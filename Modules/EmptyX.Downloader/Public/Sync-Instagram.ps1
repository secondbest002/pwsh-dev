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

        [string]$Path = [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "ig_watchlist.json"),

        [switch]$PassThru
    )

    if (-not $Force -and (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue)) {
        $Safety = Get-SafetyStatus -Platform "Instagram"
        if ($Safety.IsBlocked) {
            Write-Warning "Sync-Instagram blocked by active Instagram safety cooldown ($($Safety.Type): $($Safety.Reason)). Use -Force to override."
            Write-Error "Execution blocked by Instagram safety system."
            $global:LASTEXITCODE = 3
            if ($PassThru) {
                return [PSCustomObject]@{
                    Success        = $false
                    ExitCode       = 3
                    ErrorCategory  = "SAFETY_BLOCKED"
                    WatchlistPath  = $Path
                    MatchedCount   = 0
                    ProcessedCount = 0
                    SucceededCount = 0
                    FailedCount    = 0
                    StoppedEarly   = $true
                    StopReason     = $Safety.Reason
                    DryRun         = [bool]$DryRun
                    Results        = @()
                }
            }
            return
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
                MatchedCount   = 0
                ProcessedCount = 0
                SucceededCount = 0
                FailedCount    = 0
                StoppedEarly   = $true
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
                MatchedCount   = 0
                ProcessedCount = 0
                SucceededCount = 0
                FailedCount    = 0
                StoppedEarly   = $true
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
                Success        = $true
                ExitCode       = 0
                ErrorCategory  = "OK"
                WatchlistPath  = $Path
                MatchedCount   = 0
                ProcessedCount = 0
                SucceededCount = 0
                FailedCount    = 0
                StoppedEarly   = $false
                StopReason     = $null
                DryRun         = [bool]$DryRun
                Results        = @()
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

    foreach ($Account in $Accounts) {
        $Username = [string]$Account.username
        if ([string]::IsNullOrWhiteSpace($Username)) { continue }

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
            if ($AcctExit -in @(2, 3)) {
                $StoppedEarly = $true
                $StopReason = if ($AcctExit -eq 3) { "Rate limited (exit code 3)" } else { "Authentication required (exit code 2)" }
                Write-Warning "Stopping Sync-Instagram batch early after '$Username': $StopReason"
                break
            }
        }
    }

    $FinalExit = if ($StoppedEarly -or $FailedCount -gt 0) { $LastFailureCode } else { 0 }
    $global:LASTEXITCODE = $FinalExit

    if ($PassThru) {
        return [PSCustomObject]@{
            Success        = ($FinalExit -eq 0)
            ExitCode       = $FinalExit
            ErrorCategory  = if ($FinalExit -eq 3) { "RATE_LIMITED" } elseif ($FinalExit -eq 2) { "AUTH_REQUIRED" } elseif ($FinalExit -ne 0) { "PARTIAL_FAILURE" } else { "OK" }
            WatchlistPath  = $Path
            MatchedCount   = $Accounts.Count
            ProcessedCount = $ProcessedCount
            SucceededCount = $SucceededCount
            FailedCount    = $FailedCount
            StoppedEarly   = $StoppedEarly
            StopReason     = $StopReason
            DryRun         = [bool]$DryRun
            Results        = @($Results.ToArray())
        }
    }
}
