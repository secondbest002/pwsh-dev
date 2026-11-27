# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  IGHarvest.ps1 :: Bulk Instagram Profile Downloader                          ║
# ║  Fetch followings -> fzf multi-select -> Download all selected               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()

function Get-IGDownloadedAccountSet {
    <#
    .SYNOPSIS
        Builds a case-insensitive set of successfully downloaded Instagram account/video IDs.
    #>
    [CmdletBinding()]
    param([object[]]$Records)

    $DownloadedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($Rec in @($Records)) {
        if (-not $Rec -or $Rec.Platform -ne 'Instagram') {
            continue
        }

        # Strict Success=true filter; backward-compatible when legacy records omit Success
        $HasSuccessProp = $false
        if ($Rec -is [hashtable]) {
            $HasSuccessProp = $Rec.ContainsKey('Success')
        }
        elseif ($null -ne $Rec.PSObject.Properties['Success']) {
            $HasSuccessProp = $true
        }
        if ($HasSuccessProp -and $Rec.Success -ne $true) {
            continue
        }

        foreach ($Candidate in @($Rec.VideoId, $Rec.Account)) {
            if ($Candidate) {
                $Clean = ([string]$Candidate).Trim().TrimStart('@')
                if ($Clean) {
                    $null = $DownloadedSet.Add($Clean)
                }
            }
        }
    }
    return $DownloadedSet
}

function Test-IGFzfAvailable {
    <#
    .SYNOPSIS
        Checks whether fzf is available on PATH.
    #>
    return ($null -ne (Get-Command fzf -ErrorAction SilentlyContinue))
}

function Invoke-IGFzfSelection {
    <#
    .SYNOPSIS
        Opens interactive fzf multi-select for Instagram accounts.
    #>
    param([string[]]$Accounts)
    return ($Accounts | fzf -m --prompt "Select accounts: ")
}

# ─────────────────────────────────────────────────────────────────────────────
# GET-IGFOLLOWINGS :: Fetch accounts a user follows
# ─────────────────────────────────────────────────────────────────────────────
function Get-IGFollowings {
    <#
    .SYNOPSIS
        Fetches the list of accounts an Instagram user follows.
    .DESCRIPTION
        Uses instaloader to retrieve the following list. Supports Netscape cookies.txt,
        browser cookie extraction (--browser-cookies), and legacy instaloader sessions.
        Results are cached locally for 24 hours.
    .PARAMETER Username
        Instagram username to get followings from.
    .PARAMETER Refresh
        Force refresh the cache, fetch fresh data from Instagram.
    .PARAMETER Limit
        Maximum number of followings to fetch (0 = all).
    .EXAMPLE
        Get-IGFollowings esc.yudaa
    .EXAMPLE
        Get-IGFollowings esc.yudaa -Refresh -Limit 100
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Username,

        [switch]$Refresh,

        [int]$Limit = 0
    )

    # Cache paths
    $CacheDir = Join-Path $env:APPDATA "EmptyX\followings_cache"
    $CacheFile = Join-Path $CacheDir "$Username.json"
    $CacheMetaFile = Join-Path $CacheDir "$Username.meta.json"

    # Check cache (valid for 24 hours)
    if (-not $Refresh -and (Test-Path $CacheFile) -and (Test-Path $CacheMetaFile)) {
        $Meta = Get-Content $CacheMetaFile | ConvertFrom-Json
        $CacheAge = (Get-Date) - [datetime]$Meta.FetchedAt

        if ($CacheAge.TotalHours -lt 24) {
            Write-Verbose "[IGFollowings] Using cached data (age: $($CacheAge.TotalHours.ToString('F1'))h)"
            return Get-Content $CacheFile | ConvertFrom-Json
        }
    }

    # Ensure cache directory exists
    if (-not (Test-Path $CacheDir)) {
        New-Item -Path $CacheDir -ItemType Directory -Force | Out-Null
    }

    # Call Python helper
    $HelperPath = Join-Path $Script:DLModuleRoot "Private\Resources\Python\ig_followings.py"
    if (-not (Test-Path $HelperPath)) {
        $HelperPath = Join-Path $Script:DLModuleRoot "Helpers\ig_followings.py"
    }

    if (-not (Test-Path $HelperPath)) {
        Write-Error "[IGFollowings] Python helper not found: $HelperPath"
        return @()
    }

    Write-Host "Fetching followings for @$Username..." -ForegroundColor Cyan

    $ArgList = [System.Collections.Generic.List[string]]::new()
    $ArgList.Add($HelperPath)
    $ArgList.Add($Username)
    $ArgList.Add("--json")

    # Resolve Auth using canonical precedence: Cookies > Browser > Legacy Session
    $CookiePath = Get-DLConfig -Key "InstagramCookiePath"
    $Browser = Get-DLConfig -Key "InstagramBrowser"
    $SessionUser = Get-DLConfig -Key "LastRegisteredIGUser"

    if ($CookiePath -and (Test-Path $CookiePath -PathType Leaf)) {
        $ArgList.Add("--cookies")
        $ArgList.Add($CookiePath)
        Write-Verbose "[IGFollowings] Using cookies: $CookiePath"
    }
    elseif ($Browser) {
        if ($CookiePath) {
            Write-Verbose "[IGFollowings] Configured InstagramCookiePath not found ($CookiePath); falling back to InstagramBrowser '$Browser'."
        }
        $ArgList.Add("--browser-cookies")
        $ArgList.Add($Browser)
        Write-Verbose "[IGFollowings] Using browser cookies: $Browser"
    }
    elseif ($SessionUser) {
        $SessionPath = Join-Path $env:LOCALAPPDATA "Instaloader\session-$SessionUser"
        if (Test-Path $SessionPath) {
            Write-Verbose "[IGFollowings] Using session: $SessionUser"
            $ArgList.Add("--session")
            $ArgList.Add($SessionPath)
        }
        else {
            Write-Warning "[IGFollowings] Session file for '$SessionUser' not found at $SessionPath."
        }
    }
    else {
        Write-Warning "[IGFollowings] No Instagram authentication configured. Run: Set-IGAuth -Browser firefox (or Set-IGAuth -CookiePath <path>)."
    }

    # Throttling
    $Delay = Get-DLConfig -Key "RequestDelay"
    if ($Delay -gt 0) {
        $ArgList.Add("--delay")
        $ArgList.Add([string]$Delay)
    }

    if ($Limit -gt 0) {
        $ArgList.Add("--limit")
        $ArgList.Add([string]$Limit)
    }

    try {
        $Output = Invoke-DLPython -ArgumentList $ArgList.ToArray() 2>&1

        # Debug: Dump output to verbose
        $Output | ForEach-Object { Write-Verbose "[Python] $_" }

        # Separate stderr (progress) from stdout (JSON)
        $JsonOutput = $Output | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('[') }

        if ($JsonOutput) {
            $Followings = $JsonOutput | ConvertFrom-Json

            # Save to cache
            $Followings | ConvertTo-Json | Set-Content $CacheFile -Encoding UTF8
            @{
                FetchedAt = (Get-Date).ToString("o")
                Count     = @($Followings).Count
                Username  = $Username
            } | ConvertTo-Json | Set-Content $CacheMetaFile -Encoding UTF8

            Write-Host "Found $(@($Followings).Count) accounts" -ForegroundColor Green
            return $Followings
        }
        else {
            $OutputText = ($Output | Out-String)
            if ($OutputText -match "Rate Limit/Soft Ban") {
                Write-Warning "Instagram Refused Connection (Soft Ban)"
            }
            elseif ($OutputText -match "database is locked|DPAPI|App-Bound|Failed to load browser cookies|No Instagram cookies extracted") {
                Write-Warning "Failed extracting browser cookies. On Windows, prefer Firefox ('Set-IGAuth -Browser firefox') or export Netscape cookies.txt ('Set-IGAuth -CookiePath <path>')."
            }
            elseif ($OutputText -match "Login required") {
                Write-Warning "Login required. Run: Set-IGAuth -Browser firefox (or Set-IGAuth -CookiePath <path>)"
            }
            else {
                Write-Warning "No data returned from discovery helper."
            }
            return @()
        }
    }
    catch {
        Write-Error "[IGFollowings] Failed: $_"
        return @()
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# GET-IGHARVEST :: Main Bulk Downloader with fzf
# ─────────────────────────────────────────────────────────────────────────────
function Get-IGHarvest {
    <#
    .SYNOPSIS
        Bulk download Instagram profiles using fzf for selection.
    .DESCRIPTION
        Fetches the following list from a source account, lets you select
        multiple accounts interactively using fzf, then downloads them all.
    .PARAMETER SourceAccount
        Instagram username to fetch followings from.
    .PARAMETER Refresh
        Force refresh the followings cache.
    .PARAMETER SkipDownloaded
        Filter out accounts that are already successfully recorded in Instagram download history.
    .PARAMETER Cooldown
        Seconds to wait between downloads (default: 30).
    .EXAMPLE
        Get-IGHarvest esc.yudaa
    .EXAMPLE
        Get-IGHarvest esc.yudaa -SkipDownloaded
    .EXAMPLE
        ig-harvest esc.yudaa -Cooldown 60
    #>
    [CmdletBinding()]
    [Alias("ig-harvest", "igh")]
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [string]$SourceAccount,

        [switch]$Manual,

        [string[]]$UserList,

        [switch]$Refresh,

        [switch]$SkipDownloaded,

        [int]$Cooldown = 30,

        [int]$Limit = 0
    )

    # 0. Safety Check - Priority #1
    if (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue) {
        $Safety = Get-SafetyStatus -Platform "Instagram"
        if ($Safety.IsBlocked) {
            Write-Warning "SAFETY BLOCK ACTIVE: $($Safety.Reason). Cooldown: $($Safety.EstimatedRecovery)"
            return
        }
    }

    # Check fzf is installed
    if (-not (Test-IGFzfAvailable)) {
        Write-Error "fzf is not installed. Install with: scoop install fzf"
        return
    }

    Write-Host "`n--- Instagram Harvest ---`n" -ForegroundColor Cyan

    $Followings = @()

    if ($UserList) {
        $Followings = @($UserList)
        Write-Host "Using provided UserList ($($Followings.Count) accounts)" -ForegroundColor Gray
    }
    elseif ($Manual) {
        Write-Host "Manual Mode: Discovery phase active..." -ForegroundColor Gray
        $RawText = Get-Clipboard -Raw
        if ($RawText) {
            $Usernames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $Noise = @("https", "http", "www", "instagram", "com", "instagr", "am", "reels", "p", "explore", "stories", "direct", "accounts")

            [regex]::Matches($RawText, 'instagram\.com/(?:reels/|p/|stories/)?([a-zA-Z0-9._]{1,30})') | ForEach-Object {
                if ($_.Groups[1].Value -notin $Noise) { $Usernames.Add($_.Groups[1].Value) | Out-Null }
            }
            [regex]::Matches($RawText, '@([a-zA-Z0-9._]{1,30})') | ForEach-Object {
                $Usernames.Add($_.Groups[1].Value) | Out-Null
            }
            $Words = $RawText -split '[\s,;''"()\[\]{}!]+'
            foreach ($Word in $Words) {
                $Clean = $Word -replace '^@', ''
                if ($Clean -match '^[a-zA-Z0-9._]{1,30}$' -and $Clean -notin $Noise) {
                    $Usernames.Add($Clean) | Out-Null
                }
            }

            $Followings = @($Usernames | Sort-Object)

            if ($Followings.Count -gt 0) {
                Write-Host "Extracted $($Followings.Count) usernames from clipboard." -ForegroundColor Green
            }
            else {
                Write-Host "Clipboard contained data, but no valid usernames found." -ForegroundColor Yellow
                return
            }
        }
        else {
            Write-Host "Clipboard is empty! Use the JS snippet in Chrome first." -ForegroundColor Yellow
            return
        }
    }
    elseif ($SourceAccount) {
        $Followings = @(Get-IGFollowings -Username $SourceAccount -Refresh:$Refresh -Limit $Limit)
    }
    else {
        Write-Error "No input source. Specify -SourceAccount, -Manual (Clipboard), or -UserList."
        return
    }

    if (-not $Followings -or $Followings.Count -eq 0) {
        $TargetStr = if ($SourceAccount) { "@$SourceAccount" } else { "Manual Input" }
        Write-Warning "No followings found for $TargetStr"
        return
    }

    # 2. Filter already downloaded (strictly Platform=Instagram and Success=true)
    if ($SkipDownloaded) {
        $HistoryRecords = @(Get-DLHistory -Platform Instagram -ErrorAction SilentlyContinue)
        $DownloadedSet = Get-IGDownloadedAccountSet -Records $HistoryRecords
        $OriginalCount = $Followings.Count
        $Followings = @($Followings | Where-Object {
            $CleanAccount = ([string]$_).Trim().TrimStart('@')
            -not $DownloadedSet.Contains($CleanAccount)
        })
        $Skipped = $OriginalCount - $Followings.Count

        if ($Skipped -gt 0) {
            Write-Host "Filtered out $Skipped already-downloaded accounts" -ForegroundColor Yellow
        }
    }

    if ($Followings.Count -eq 0) {
        Write-Host "All accounts already downloaded!" -ForegroundColor Green
        return
    }

    # 3. FZF multi-select
    Write-Host "Opening FZF selection..." -ForegroundColor Gray

    $Selected = Invoke-IGFzfSelection -Accounts $Followings

    if (-not $Selected) {
        Write-Host "No accounts selected. Operation cancelled." -ForegroundColor Gray
        return
    }

    $Selected = @($Selected)

    Write-Host "Selected $($Selected.Count) account(s) for sequential harvest:" -ForegroundColor Green
    $Selected | ForEach-Object { Write-Host "  @$_" -ForegroundColor Gray }

    $Confirm = Read-Host "   Proceed with sequential harvest? [Y/n]"
    if ($Confirm -match '^[Nn]') {
        Write-Host "Harvest cancelled by user." -ForegroundColor Gray
        return
    }

    # 5. Sequential Execution (Safety-First)
    $SuccessCount = 0
    $FailedCount = 0
    $ConsecutiveErrors = 0
    $DangerLevel = 0
    $InEmergencyMode = $false
    $Total = $Selected.Count
    $FailedAccounts = @()

    Write-Host "Starting Sequential Harvest..." -ForegroundColor Cyan

    foreach ($Account in $Selected) {
        $Idx = $SuccessCount + $FailedCount + 1

        if ($DangerLevel -ge 2 -and -not $InEmergencyMode) {
            $InEmergencyMode = $true
            Write-Warning "SMART AWARENESS: Danger detected. Activating Emergency Pacing."
        }

        $StatusIcon = if ($InEmergencyMode) { "[SHIELD] " } else { "" }
        Write-Host "[$Idx/$Total] $StatusIcon Processing @$Account..." -ForegroundColor Gray

        try {
            $Result = Get-Instagram -Target $Account -PassThru -NoSort -EmergencyMode:$InEmergencyMode -ErrorAction Stop

            if ($Result.Success) {
                $SuccessCount++
                $ConsecutiveErrors = 0
                if ($DangerLevel -gt 0) { $DangerLevel-- }
                Write-Host "Successfully processed @$Account" -ForegroundColor Green
            }
            else {
                $FailedCount++
                $FailedAccounts += $Account
                $ConsecutiveErrors++
                $DangerLevel++

                $ErrorMsg = if ($Result -and $null -ne $Result.ExitCode) { "ExitCode $($Result.ExitCode)" } else { "Unknown Failure" }
                Write-Warning "   Failed @$Account`: $ErrorMsg"

                if ($ConsecutiveErrors -ge 3) {
                    Write-Error "CIRCUIT BREAKER TRIPPED! 3 consecutive failures. Stopping."
                    break
                }
            }
        }
        catch {
            $FailedCount++
            $FailedAccounts += $Account
            $ConsecutiveErrors++
            $DangerLevel++
            Write-Warning "   Critical Error for @$Account`: $($_.Exception.Message)"

            if ($ConsecutiveErrors -ge 3) {
                Write-Error "CIRCUIT BREAKER TRIPPED by critical errors."
                break
            }
        }

        $MinS = if ($InEmergencyMode) { 60 } else { 10 }
        $MaxS = if ($InEmergencyMode) { 180 } else { 30 }
        $CooldownTime = Get-Random -Minimum $MinS -Maximum $MaxS

        if ($Idx -lt $Total) {
            Write-Host "Cooling down for $($CooldownTime)s..." -ForegroundColor Gray
            Start-Sleep -Seconds $CooldownTime
        }
    }

    Write-Host "`n--- Harvest Complete ---" -ForegroundColor Green
    Write-Host "  Downloaded: $SuccessCount" -ForegroundColor Cyan
    if ($FailedCount -gt 0) {
        Write-Host "  Failed:     $FailedCount" -ForegroundColor Yellow
        foreach ($Fail in $FailedAccounts) {
            Write-Host "    @$Fail" -ForegroundColor Gray
        }
    }
}
