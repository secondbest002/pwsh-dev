# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  IGHarvest.ps1 :: Bulk Instagram Profile Downloader                          ║
# ║  Fetch followings → fzf multi-select → Download all selected                 ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()
# ─────────────────────────────────────────────────────────────────────────────
# GET-IGFOLLOWINGS :: Fetch accounts a user follows
# ─────────────────────────────────────────────────────────────────────────────
function Get-IGFollowings {
    <#
    .SYNOPSIS
        Fetches the list of accounts an Instagram user follows.
    .DESCRIPTION
        Uses instaloader to retrieve the following list. Requires authentication
        for private accounts. Results are cached locally for 24 hours.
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
    $HelperPath = Join-Path $Script:DLModuleRoot "Helpers\ig_followings.py"

    if (-not (Test-Path $HelperPath)) {
        Write-Error "[IGFollowings] Python helper not found: $HelperPath"
        return @()
    }

    Write-SereneLog "Fetching followings for @$Username..." -Style Info

    $ArgList = @($HelperPath, $Username, "--json")

    # Resolve Auth (Cookies > Session)
    $CookiePath = Get-DLConfig -Key "InstagramCookiePath"
    $SessionUser = Get-DLConfig -Key "LastRegisteredIGUser"

    if ($CookiePath -and (Test-Path $CookiePath)) {
        $ArgList += @("--cookies", $CookiePath)
        Write-Verbose "[IGFollowings] Using cookies: $CookiePath"
    }
    elseif ($SessionUser) {
        $SessionPath = Join-Path $env:LOCALAPPDATA "Instaloader\session-$SessionUser"
        if (Test-Path $SessionPath) {
            Write-Verbose "[IGFollowings] Using session: $SessionUser"
            $ArgList += @("--session", $SessionPath)
        }
        else {
            Write-Warning "[IGFollowings] Session file for '$SessionUser' not found at $SessionPath."
        }
    }

    # Throttling
    $Delay = Get-DLConfig -Key "RequestDelay"
    if ($Delay -gt 0) {
        $ArgList += @("--delay", $Delay)
    }

    if ($Limit -gt 0) {
        $ArgList += @("--limit", $Limit)
    }

    try {
        $Output = & python @ArgList 2>&1

        # Debug: Dump output to verbose
        $Output | ForEach-Object { Write-Verbose "[Python] $_" }

        # Separate stderr (progress) from stdout (JSON)
        $JsonOutput = $Output | Where-Object { $_ -is [string] -and $_.StartsWith('[') }

        if ($JsonOutput) {
            $Followings = $JsonOutput | ConvertFrom-Json

            # Save to cache
            $Followings | ConvertTo-Json | Set-Content $CacheFile -Encoding UTF8
            @{
                FetchedAt = (Get-Date).ToString("o")
                Count     = $Followings.Count
                Username  = $Username
            } | ConvertTo-Json | Set-Content $CacheMetaFile -Encoding UTF8

            Write-SereneLog "Found $($Followings.Count) accounts" -Style Success
            return $Followings
        }
        else {
            if ($Output -match "Rate Limit/Soft Ban") {
                Write-SereneLog "Instagram Refused Connection (Soft Ban)" -Style Warning
                Write-SereneLog "This usually means you've scraped too much recently or the login is flagged." -Style Muted -Indent 1
                Write-SereneLog "Try again in a few hours/days." -Style Muted -Indent 1
            }
            elseif ($Output -match "Login required") {
                Write-SereneLog "Login required. Run: Initialize-IGSession -Username <your_user>" -Style Warning -Icon (Get-EXGlyph "Config")
            }
            else {
                Write-SereneLog "No data returned from discovery helper." -Style Warning
                # Debug output remains muted
                $Output | Where-Object { $_ -notmatch "^\[DEBUG\]" } | ForEach-Object { Write-SereneLog $_ -Style Muted -Indent 1 }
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
        Filter out accounts that are already in download history.
    .PARAMETER Cooldown
        Seconds to wait between downloads (default: 30).
    .EXAMPLE
        Get-IGHarvest esc.yudaa
        # Opens fzf with all accounts @esc.yudaa follows
    .EXAMPLE
        Get-IGHarvest esc.yudaa -SkipDownloaded
        # Only shows accounts not yet downloaded
    .EXAMPLE
        ig-harvest esc.yudaa -Cooldown 60
        # Waits 60s between each download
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

    # 0. Safety Check (Context B) - Priority #1
    if (Get-Command Get-SafetyStatus -ErrorAction SilentlyContinue) {
        $Safety = Get-SafetyStatus -Platform "Instagram"
        if ($Safety.IsBlocked) {
            if (Get-Command Write-DLStatus -ErrorAction SilentlyContinue) {
                Write-DLStatus -Title "Recovery Mode Active" `
                    -Message "Operations halted to protect account." `
                    -Reason $Safety.Reason `
                    -Cooldown $Safety.EstimatedRecovery `
                    -Type "Recovery"
            }
            else {
                Write-Warning "󰈸󰈸 SAFETY BLOCK ACTIVE: $($Safety.Reason). Cooldown: $($Safety.EstimatedRecovery)"
            }
            return
        }
    }

    # Check fzf is installed
    if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
        Write-Error "fzf is not installed. Install with: scoop install fzf"
        return
    }

    Write-DLHeader -Title "Instagram Harvest" -Subtitle "Bulk Profile Downloader" -Icon ([char]0xF030)

    $Followings = @()

    if ($UserList) {
        $Followings = @($UserList)
        Write-SereneLog "Using provided UserList ($($Followings.Count) accounts)" -Style Info
    }
    elseif ($Manual) {
        Write-SereneLog "Manual Mode: Discovery phase active..." -Style Info
        $RawText = Get-Clipboard -Raw
        if ($RawText) {
            # Robust Multi-Stage Sanitization
            $Usernames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $Noise = @("https", "http", "www", "instagram", "com", "instagr", "am", "reels", "p", "explore", "stories", "direct", "accounts")

            # 1. URL patterns
            [regex]::Matches($RawText, 'instagram\.com/(?:reels/|p/|stories/)?([a-zA-Z0-9._]{1,30})') | ForEach-Object {
                if ($_.Groups[1].Value -notin $Noise) { $Usernames.Add($_.Groups[1].Value) | Out-Null }
            }
            # 2. @ patterns
            [regex]::Matches($RawText, '@([a-zA-Z0-9._]{1,30})') | ForEach-Object {
                $Usernames.Add($_.Groups[1].Value) | Out-Null
            }
            # 3. Word-based extraction (fallback)
            $Words = $RawText -split '[\s,;''"()\[\]{}!]+'
            foreach ($Word in $Words) {
                $Clean = $Word -replace '^@', ''
                if ($Clean -match '^[a-zA-Z0-9._]{1,30}$' -and $Clean -notin $Noise) {
                    $Usernames.Add($Clean) | Out-Null
                }
            }

            $Followings = $Usernames | Sort-Object

            if ($Followings.Count -gt 0) {
                # Visual Audit: Show discovery table before selection
                if (Test-EXVSAvailable) {
                    $DiscoveryData = @{}
                    for ($i = 0; $i -lt $Followings.Count; $i++) {
                        $DiscoveryData["$($i+1)"] = "@$($Followings[$i])"
                        if ($i -ge 19) {
                            # Cap preview to 20 items to keep it serene
                            $DiscoveryData["+"] = "$($Followings.Count - 20) more..."
                            break
                        }
                    }
                    Write-SereneTable -Title "Discovered Usernames" -Data $DiscoveryData
                }
                else {
                    Write-SereneLog "Extracted $($Followings.Count) usernames from clipboard." -Style Success
                }
            }
            else {
                Write-SereneLog "Clipboard contained data, but no valid usernames found." -Style Error -Indent 1
                return
            }
        }
        else {
            Write-SereneLog "Clipboard is empty! Use the JS snippet in Chrome first." -Style Error
            return
        }
    }
    elseif ($SourceAccount) {
        $Followings = Get-IGFollowings -Username $SourceAccount -Refresh:$Refresh -Limit $Limit
    }
    else {
        Write-DLError -Message "No input source" -Hint "Specify -SourceAccount, -Manual (Clipboard), or -UserList."
        return
    }

    if (-not $Followings -or $Followings.Count -eq 0) {
        $TargetStr = if ($SourceAccount) { "@$SourceAccount" } else { "Manual Input" }
        Write-Warning "No followings found for $TargetStr"
        return
    }

    # 2. Filter already downloaded (optional)
    if ($SkipDownloaded) {
        $Downloaded = @((Get-DLHistory -Platform Instagram -ErrorAction SilentlyContinue).VideoId)
        $OriginalCount = $Followings.Count
        $Followings = $Followings | Where-Object { $_ -notin $Downloaded }
        $Skipped = $OriginalCount - $Followings.Count

        if ($Skipped -gt 0) {
            Write-SereneLog "Filtered out $Skipped already-downloaded accounts" -Style Warning
        }
    }

    if ($Followings.Count -eq 0) {
        Write-SereneLog "All accounts already downloaded!" -Style Success
        return
    }

    # 3. FZF multi-select (Serenified)
    Write-SereneLog "Opening FZF selection..." -Style Info

    # Serene Palette for FZF
    $FzfColors = "fg:#d8dee9,bg:-1,hl:#88c0d0,fg+:#d8dee9,bg+:#4c566a,hl+:#88c0d0,info:#b8a9c9,prompt:#7c9cb4,pointer:#a3be8c,marker:#a3be8c,spinner:#b8a9c9,header:#7c9cb4"
    $FzfIcon = Get-EXGlyph "Select"
    $FzfHeader = "$FzfIcon SELECT ACCOUNTS (TAB=Mark, ENTER=Harvest)"

    # Improved fzf command with Serene Design
    $Selected = $Followings | fzf --ansi -m `
        --color "$FzfColors" `
        --header "$FzfHeader" `
        --pointer "➜" `
        --marker " " `
        --prompt "󰓫 " `
        --preview "echo 'Instagram Profile: instagram.com/{}'" `
        --preview-window "top:1:sharp"

    if (-not $Selected) {
        Write-SereneLog "No accounts selected. Operation cancelled." -Style Muted
        return
    }

    # Ensure $Selected is an array
    $Selected = @($Selected)

    # EXVS Summary of Selection
    if (Test-EXVSAvailable) {
        $SelectionList = $Selected | ForEach-Object { "@$_" }
        Write-SereneBox -Title "Harvest Queue" -Content $SelectionList -Icon (Get-EXGlyph "Download") -Style "cyan"
    }
    else {
        Write-SereneLog "Selected $($Selected.Count) account(s) for sequential harvest:" -Style Success
        $Selected | ForEach-Object { Write-SereneLog "@$_" -Style Muted -Indent 1 }
    }

    $Confirm = Read-Host "   󰋼 Proceed with sequential harvest? [Y/n]"
    if ($Confirm -match '^[Nn]') {
        Write-SereneLog "Harvest cancelled by user." -Style Muted
        return
    }

    # 5. Sequential Execution (Safety-First)
    $SuccessCount = 0
    $FailedCount = 0
    $ConsecutiveErrors = 0
    $DangerLevel = 0 # Track non-fatal warnings
    $InEmergencyMode = $false
    $Total = $Selected.Count
    $FailedAccounts = @()

    Write-SereneLog "Starting Sequential Harvest..." -Style Custom

    foreach ($Account in $Selected) {
        $Idx = $SuccessCount + $FailedCount + 1

        # Smart Awareness: Trigger Emergency Mode if connection feels "hot"
        if ($DangerLevel -ge 2 -and -not $InEmergencyMode) {
            $InEmergencyMode = $true
            Write-SereneLog "🛡️  SMART AWARENESS: Danger detected. Activating Emergency Pacing." -Style Warning
        }

        $StatusIcon = if ($InEmergencyMode) { "🛡️ " } else { "" }
        Write-SereneLog "[$Idx/$Total] $StatusIcon Processing @$Account..." -Style Info

        try {
            # Execute download via Public Facade
            $Result = Get-Instagram -Target $Account -PassThru -NoSort -EmergencyMode:$InEmergencyMode -ErrorAction Stop

            if ($Result.Success) {
                $SuccessCount++
                $ConsecutiveErrors = 0
                # Slowly decrease danger level on success
                if ($DangerLevel -gt 0) { $DangerLevel-- }
                Write-SereneLog "Successfully processed @$Account" -Style Success -Indent 1
            }
            else {
                $FailedCount++
                $FailedAccounts += $Account
                $ConsecutiveErrors++
                $DangerLevel++ # Increase danger level on warning/failure

                $ErrorMsg = if ($Result.Posts.Error) { $Result.Posts.Error } else { "Unknown Failure" }
                Write-Warning "   󰅚 Failed @$Account`: $ErrorMsg"

                # Immediate Trip for Rate Limits
                if ($Result.Posts.ErrorType -eq "RateLimit" -or $ErrorMsg -match "429|rate.limit") {
                    Write-Error "󰈸󰈸 RATE LIMIT DETECTED. Stopping harvest to protect account."
                    break
                }

                # Check consecutive errors
                if ($ConsecutiveErrors -ge 3) {
                    Write-Error "󰈸󰈸 CIRCUIT BREAKER TRIPPED! 3 consecutive failures. Stopping."
                    break
                }
            }
        }
        catch {
            $FailedCount++
            $FailedAccounts += $Account
            $ConsecutiveErrors++
            $DangerLevel++
            Write-Warning "   󱐋 Critical Error for @$Account`: $($_.Exception.Message)"

            if ($ConsecutiveErrors -ge 3) {
                Write-Error "󰈸󰈸 CIRCUIT BREAKER TRIPPED by critical errors."
                break
            }
        }

        # Serene Cooldown (Randomized to look human)
        # In Emergency Mode, baseline cooldown between ACCOUNTS is also increased
        $MinS = if ($InEmergencyMode) { 60 } else { 10 }
        $MaxS = if ($InEmergencyMode) { 180 } else { 30 }
        $CooldownTime = Get-Random -Minimum $MinS -Maximum $MaxS

        if ($Idx -lt $Total) {
            Write-SereneLog "Cooling down for $($CooldownTime)s..." -Style Muted -Indent 1
            Start-Sleep -Seconds $CooldownTime
        }
    }

    # 6. Summary (EXVS Mode)
    if (Test-EXVSAvailable) {
        $ResultsSummary = @(
            @{ label = "Success"; value = $SuccessCount; total = $Total; color = "success" }
            @{ label = "Failed"; value = $FailedCount; total = $Total; color = "high" }
        )
        Write-SereneBreakdown -Title "Harvest Results" -Items $ResultsSummary

        if ($FailedCount -gt 0) {
            $FailList = $FailedAccounts | ForEach-Object { "@$_" }
            Write-SereneBox -Title "Failed Accounts" -Content $FailList -Icon (Get-EXGlyph "Error") -Style "red"
        }
    }
    else {
        Write-SereneLog "Harvest Complete" -Style Success
        Write-SereneLog "Downloaded: $SuccessCount" -Style Info -Indent 1
        if ($FailedCount -gt 0) {
            Write-SereneLog "Failed: $FailedCount" -Style Error -Indent 1
            foreach ($Fail in $FailedAccounts) {
                Write-SereneLog "@$Fail" -Style Muted -Indent 2
            }
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# INITIALIZE-IGSESSION :: Setup instaloader session
# ─────────────────────────────────────────────────────────────────────────────

