function Manage-IGWatchlist {
    <#
    .SYNOPSIS
        Manages the declarative Instagram watchlist (%APPDATA%\EmptyX\Downloader\ig_watchlist.json).

    .DESCRIPTION
        Provides a unified CLI (alias: ig-watch) for listing, initializing, adding, updating,
        enabling, disabling, removing, and bulk-importing followings into ig_watchlist.json via
        core.watchlist. Imported followings default to enabled = $false for safe human curation.

    .PARAMETER Action
        Watchlist sub-action: List, Add, Update, Enable, Disable, Remove, Init, or ImportFollowings.

    .PARAMETER Username
        Target Instagram handle (leading '@' is stripped automatically).

    .PARAMETER Types
        Content types to sync for this account: Posts, Reels, Stories, Highlights, Tagged.

    .PARAMETER Tags
        One or more grouping tags (supports comma-separated string or string array; alias: -Tag).

    .PARAMETER UserId
        Optional numeric Instagram user_id associated with the account.

    .PARAMETER Disabled
        Create or update the account in disabled state (enabled = $false).

    .PARAMETER IncludeDisabled
        Include disabled accounts when running -Action List.

    .PARAMETER SourceUser
        Instagram account whose followings should be fetched for -Action ImportFollowings.

    .PARAMETER FromFile
        Local text or JSON file of usernames for offline -Action ImportFollowings.

    .PARAMETER Limit
        Maximum followings to import when running -Action ImportFollowings (0 = all).

    .PARAMETER EnableImported
        Stage imported followings as enabled = $true instead of the safe enabled = $false default.

    .PARAMETER Cookies
        Explicit Netscape cookies.txt path for -Action ImportFollowings -SourceUser.

    .PARAMETER BrowserCookies
        Explicit browser spec (e.g. 'firefox:ig-archive') for -Action ImportFollowings -SourceUser.

    .PARAMETER BrowserProfile
        Optional browser profile combined with -BrowserCookies or configured InstagramBrowser.

    .PARAMETER WatchlistPath
        Override path to ig_watchlist.json (defaults to %APPDATA%\EmptyX\Downloader\ig_watchlist.json).

    .PARAMETER Force
        Overwrite existing watchlist file when running -Action Init.

    .PARAMETER PassThru
        Return a structured PSCustomObject summarizing the operation.

    .EXAMPLE
        ig-watch Add nasa -Tags "space,daily" -Types Posts,Reels

    .EXAMPLE
        ig-watch List -Tag daily

    .EXAMPLE
        ig-watch ImportFollowings -SourceUser "curator_acct" -Limit 50 -Tags "curated"
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    [Alias("ig-watch")]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("List", "Add", "Update", "Enable", "Disable", "Remove", "Init", "ImportFollowings", "Audit", "Prune")]
        [string]$Action = "List",

        [Parameter(Position = 1)]
        [string]$Username,

        [ValidateSet("Posts", "Reels", "Stories", "Highlights", "Tagged")]
        [string[]]$Types,

        [Alias("Tag")]
        [string[]]$Tags,

        [string]$UserId,

        [switch]$Disabled,

        [switch]$IncludeDisabled,

        [string]$SourceUser,

        [string]$FromFile,

        [int]$Limit = 0,

        [switch]$EnableImported,

        [string]$Cookies,

        [string]$BrowserCookies,

        [string]$BrowserProfile,

        [string]$WatchlistPath,

        [int]$MaxFailures = 3,

        [switch]$Delete,

        [string]$AccountsPath,

        [switch]$Force,

        [switch]$PassThru
    )

    $ResolvedPath = if (-not [string]::IsNullOrWhiteSpace($WatchlistPath)) {
        $WatchlistPath
    }
    else {
        [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "ig_watchlist.json")
    }

    $CleanUser = if ($Username) { $Username.Trim().TrimStart('@').Trim() } else { "" }

    $NormalizedTags = @()
    if ($Tags -and $Tags.Count -gt 0) {
        $NormalizedTags = @(
            $Tags |
                ForEach-Object { if ($_) { $_ -split ',' } } |
                ForEach-Object { $_.Trim() } |
                Where-Object { $_ }
        )
    }

    $NormalizedTypes = @()
    if ($Types -and $Types.Count -gt 0) {
        $NormalizedTypes = @(
            $Types |
                ForEach-Object { $_.Trim().ToLowerInvariant() } |
                Where-Object { $_ }
        )
    }

    $NewFailResult = {
        param([string]$Message, [int]$ExitCode = 1)
        Write-Error $Message
        $global:LASTEXITCODE = $ExitCode
        if ($PassThru) {
            return [PSCustomObject]@{
                Success       = $false
                Action        = $Action
                WatchlistPath = $ResolvedPath
                Error         = $Message
            }
        }
        return $null
    }

    if ($Action -in @("Add", "Update", "Enable", "Disable", "Remove") -and [string]::IsNullOrWhiteSpace($CleanUser)) {
        return (& $NewFailResult "Action '$Action' requires -Username." 1)
    }

    if ($Action -eq "ImportFollowings" -and [string]::IsNullOrWhiteSpace($SourceUser) -and [string]::IsNullOrWhiteSpace($FromFile)) {
        return (& $NewFailResult "Action 'ImportFollowings' requires either -SourceUser or -FromFile." 1)
    }

    $PyArgs = [System.Collections.Generic.List[string]]::new()
    $PyArgs.AddRange([string[]]@("-m", "core.watchlist"))

    switch ($Action) {
        "Init" {
            $PyArgs.Add("init")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            if ($Force) { $PyArgs.Add("--force") }
            $PyArgs.Add("--json")
        }
        "List" {
            $PyArgs.Add("list")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--json")
        }
        "Add" {
            $PyArgs.Add("add")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--username")
            $PyArgs.Add($CleanUser)
            if ($NormalizedTypes.Count -gt 0) {
                $PyArgs.Add("--content-types")
                $PyArgs.Add(($NormalizedTypes -join ","))
            }
            if ($PSBoundParameters.ContainsKey('Tags') -or $NormalizedTags.Count -gt 0) {
                $PyArgs.Add("--tags")
                $PyArgs.Add(($NormalizedTags -join ","))
            }
            if (-not [string]::IsNullOrWhiteSpace($UserId)) {
                $PyArgs.Add("--user-id")
                $PyArgs.Add($UserId.Trim())
            }
            if ($Disabled) { $PyArgs.Add("--disabled") }
            $PyArgs.Add("--json")
        }
        "Update" {
            $PyArgs.Add("update")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--username")
            $PyArgs.Add($CleanUser)
            if ($NormalizedTypes.Count -gt 0) {
                $PyArgs.Add("--content-types")
                $PyArgs.Add(($NormalizedTypes -join ","))
            }
            if ($PSBoundParameters.ContainsKey('Tags') -or $NormalizedTags.Count -gt 0) {
                $PyArgs.Add("--tags")
                $PyArgs.Add(($NormalizedTags -join ","))
            }
            if (-not [string]::IsNullOrWhiteSpace($UserId)) {
                $PyArgs.Add("--user-id")
                $PyArgs.Add($UserId.Trim())
            }
            if ($Disabled) {
                $PyArgs.Add("--disabled")
            }
            elseif ($PSBoundParameters.ContainsKey('Disabled')) {
                $PyArgs.Add("--enabled")
            }
            $PyArgs.Add("--json")
        }
        "Enable" {
            $PyArgs.Add("enable")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--username")
            $PyArgs.Add($CleanUser)
            $PyArgs.Add("--json")
        }
        "Disable" {
            $PyArgs.Add("disable")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--username")
            $PyArgs.Add($CleanUser)
            $PyArgs.Add("--json")
        }
        "Remove" {
            $PyArgs.Add("remove")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--username")
            $PyArgs.Add($CleanUser)
            $PyArgs.Add("--json")
        }
        "ImportFollowings" {
            $PyArgs.Add("import-followings")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            if (-not [string]::IsNullOrWhiteSpace($FromFile)) {
                if (-not (Test-Path $FromFile -PathType Leaf)) {
                    return (& $NewFailResult "Followings file not found: $FromFile" 1)
                }
                $PyArgs.Add("--from-file")
                $PyArgs.Add($FromFile)
            }
            else {
                $CleanSource = $SourceUser.Trim().TrimStart('@').Trim()
                $PyArgs.Add("--source-user")
                $PyArgs.Add($CleanSource)

                if (Get-Command Resolve-IGEffectiveAuth -ErrorAction SilentlyContinue) {
                    $Auth = Resolve-IGEffectiveAuth -Cookies $Cookies -BrowserCookies $BrowserCookies -BrowserProfile $BrowserProfile
                    if ($Cookies -and -not $Auth.CookieExists) {
                        return (& $NewFailResult "Cookies file not found: $Cookies" 2)
                    }
                    if ($Auth.AuthKind -eq "CookieFile" -and $Auth.CookieExists) {
                        $PyArgs.Add("--cookies")
                        $PyArgs.Add($Auth.CookiePath)
                    }
                    elseif ($Auth.AuthKind -eq "Browser" -and $Auth.Browser) {
                        $PyArgs.Add("--browser-cookies")
                        $PyArgs.Add($Auth.Browser)
                    }
                    else {
                        Write-Warning "Importing followings in anonymous mode; private/auth-gated followings may return empty."
                    }
                }
                elseif (-not [string]::IsNullOrWhiteSpace($Cookies)) {
                    $PyArgs.Add("--cookies")
                    $PyArgs.Add($Cookies)
                }
                elseif (-not [string]::IsNullOrWhiteSpace($BrowserCookies)) {
                    $PyArgs.Add("--browser-cookies")
                    $PyArgs.Add($BrowserCookies)
                }
            }

            if ($Limit -gt 0) {
                $PyArgs.Add("--limit")
                $PyArgs.Add($Limit.ToString([System.Globalization.CultureInfo]::InvariantCulture))
            }
            if ($NormalizedTags.Count -gt 0) {
                $PyArgs.Add("--tags")
                $PyArgs.Add(($NormalizedTags -join ","))
            }
            if ($NormalizedTypes.Count -gt 0) {
                $PyArgs.Add("--content-types")
                $PyArgs.Add(($NormalizedTypes -join ","))
            }
            if ($EnableImported) {
                $PyArgs.Add("--enable-imported")
            }
            $PyArgs.Add("--json")
        }
        "Audit" {
            $PyArgs.Add("audit")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--max-failures")
            $PyArgs.Add($MaxFailures.ToString([System.Globalization.CultureInfo]::InvariantCulture))
            if (-not [string]::IsNullOrWhiteSpace($AccountsPath)) {
                $PyArgs.Add("--accounts-path")
                $PyArgs.Add($AccountsPath)
            }
            $PyArgs.Add("--json")
        }
        "Prune" {
            $PyArgs.Add("prune")
            $PyArgs.Add("--path")
            $PyArgs.Add($ResolvedPath)
            $PyArgs.Add("--max-failures")
            $PyArgs.Add($MaxFailures.ToString([System.Globalization.CultureInfo]::InvariantCulture))
            if (-not [string]::IsNullOrWhiteSpace($AccountsPath)) {
                $PyArgs.Add("--accounts-path")
                $PyArgs.Add($AccountsPath)
            }
            if ($Delete) {
                $PyArgs.Add("--remove")
            }
            if (-not $PSCmdlet.ShouldProcess($ResolvedPath, "Prune Instagram watchlist (MaxFailures=$MaxFailures, Delete=$Delete)")) {
                $PyArgs.Add("--dry-run")
            }
            $PyArgs.Add("--json")
        }
    }

    $global:LASTEXITCODE = 0
    $RawOut = @(Invoke-DLPython -ArgumentList $PyArgs.ToArray())
    $PyExit = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
    $JsonText = ($RawOut | ForEach-Object { if ($null -ne $_) { $_.ToString() } }) -join "`n"

    if ($PyExit -ne 0 -or [string]::IsNullOrWhiteSpace($JsonText)) {
        $ErrExit = if ($PyExit -ne 0) { $PyExit } else { 1 }
        $ErrDetail = if (-not [string]::IsNullOrWhiteSpace($JsonText)) { $JsonText } else { "core.watchlist '$Action' failed (exit $ErrExit)." }
        return (& $NewFailResult $ErrDetail $ErrExit)
    }

    try {
        $Data = $JsonText | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        return (& $NewFailResult "Failed parsing core.watchlist JSON output: $($_.Exception.Message)" 1)
    }

    $global:LASTEXITCODE = 0

    if ($Action -eq "List") {
        $DefaultTypes = @("posts", "reels")
        if ($null -ne $Data.defaults -and $null -ne $Data.defaults.content_types) {
            $DefaultTypes = @($Data.defaults.content_types)
        }
        $TagSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($T in $NormalizedTags) { $null = $TagSet.Add($T) }

        $Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($Entry in @($Data.accounts)) {
            $IsEnabled = ($Entry.enabled -ne $false)
            if (-not $IncludeDisabled -and -not $IsEnabled) {
                continue
            }
            if ($CleanUser -and $Entry.username -ine $CleanUser) {
                continue
            }
            if ($TagSet.Count -gt 0) {
                $HasTag = $false
                foreach ($ETag in @($Entry.tags)) {
                    if ($ETag -and $TagSet.Contains([string]$ETag)) {
                        $HasTag = $true
                        break
                    }
                }
                if (-not $HasTag) { continue }
            }

            $ErrCat = if ($Entry.last_error_category) { ([string]$Entry.last_error_category).Trim().ToUpperInvariant() } else { "" }
            $Failures = if ($null -ne $Entry.consecutive_failures) { [int]$Entry.consecutive_failures } else { 0 }
            $StatusLabel = if ($ErrCat -in @("PRIVATE_ACCOUNT", "NOT_FOUND")) {
                "AutoSkip ($ErrCat)"
            }
            elseif ($ErrCat) {
                "Error ($ErrCat x$Failures)"
            }
            elseif (-not $IsEnabled) {
                "Disabled"
            }
            elseif ($Entry.last_synced_at) {
                "Ready"
            }
            else {
                "Pending"
            }

            $TypesLabel = if ($null -ne $Entry.content_types -and @($Entry.content_types).Count -gt 0) {
                (@($Entry.content_types) -join ", ")
            }
            else {
                "default ($($DefaultTypes -join ', '))"
            }

            $Rows.Add([PSCustomObject]@{
                Username            = [string]$Entry.username
                UserId              = $Entry.user_id
                Enabled             = $IsEnabled
                Types               = $TypesLabel
                Tags                = (@($Entry.tags) -join ", ")
                LastSynced          = if ($Entry.last_synced_at) { [string]$Entry.last_synced_at } else { "(never)" }
                Status              = $StatusLabel
                LastErrorCategory   = $Entry.last_error_category
                LastErrorAt         = $Entry.last_error_at
                ConsecutiveFailures = $Failures
            })
        }

        if (-not $PassThru) {
            if ($Data.exists -eq $false) {
                Write-Host "Watchlist not found at '$ResolvedPath'. Run 'ig-watch Init' or 'ig-watch Add <username>'." -ForegroundColor Yellow
            }
            elseif ($Rows.Count -eq 0) {
                Write-Host "No watchlist accounts matched filter criteria." -ForegroundColor Yellow
            }
            else {
                $Rows | Format-Table Username, Enabled, Types, Tags, LastSynced, Status -AutoSize | Out-Host
            }
            return
        }

        return [PSCustomObject]@{
            Success       = $true
            Action        = "List"
            WatchlistPath = $ResolvedPath
            Exists        = [bool]$Data.exists
            Count         = $Rows.Count
            Accounts      = @($Rows.ToArray())
            Defaults      = $Data.defaults
        }
    }

    if ($Action -eq "Init") {
        if (-not $PassThru) {
            $Verb = if ($Data.created) { "Initialized" } else { "Loaded existing" }
            Write-Host "[OK] $Verb watchlist at '$($Data.path)' ($($Data.accounts) account(s))." -ForegroundColor Green
            return
        }
        return [PSCustomObject]@{
            Success       = $true
            Action        = "Init"
            WatchlistPath = [string]$Data.path
            Created       = [bool]$Data.created
            Accounts      = [int]$Data.accounts
        }
    }

    if ($Action -in @("Add", "Update")) {
        if (-not $PassThru) {
            $StateVerb = if ($Data.added) { "Added" } else { "Updated" }
            Write-Host "[OK] $StateVerb '@$($Data.entry.username)' in watchlist '$($Data.path)'." -ForegroundColor Green
            return
        }
        return [PSCustomObject]@{
            Success       = $true
            Action        = $Action
            WatchlistPath = [string]$Data.path
            Added         = [bool]$Data.added
            Updated       = [bool]$Data.updated
            Username      = [string]$Data.entry.username
            Entry         = $Data.entry
        }
    }

    if ($Action -in @("Enable", "Disable")) {
        if (-not $PassThru) {
            $StateWord = if ($Data.enabled) { "Enabled (error state cleared)" } else { "Disabled" }
            Write-Host "[OK] $StateWord '@$($Data.username)' in '$($Data.path)'." -ForegroundColor Green
            return
        }
        return [PSCustomObject]@{
            Success       = $true
            Action        = $Action
            WatchlistPath = [string]$Data.path
            Updated       = [bool]$Data.updated
            Username      = [string]$Data.username
            Enabled       = [bool]$Data.enabled
            Entry         = $Data.entry
        }
    }

    if ($Action -eq "Remove") {
        if (-not $PassThru) {
            Write-Host "[OK] Removed '@$($Data.username)' from '$($Data.path)'." -ForegroundColor Green
            return
        }
        return [PSCustomObject]@{
            Success       = $true
            Action        = "Remove"
            WatchlistPath = [string]$Data.path
            Removed       = [bool]$Data.removed
            Username      = [string]$Data.username
        }
    }

    if ($Action -eq "ImportFollowings") {
        if (-not $PassThru) {
            Write-Host "[OK] Imported: $($Data.imported_count), AlreadyTracked: $($Data.skipped_existing_count) (Enabled: $($Data.enabled))" -ForegroundColor Green
            if (-not $Data.enabled -and [int]$Data.imported_count -gt 0) {
                Write-Host "     Activate chosen accounts via: ig-watch Enable <username>" -ForegroundColor Gray
            }
            return
        }
        return [PSCustomObject]@{
            Success              = $true
            Action               = "ImportFollowings"
            WatchlistPath        = [string]$Data.path
            ImportedCount        = [int]$Data.imported_count
            AlreadyTrackedCount  = [int]$Data.skipped_existing_count
            SkippedExistingCount = [int]$Data.skipped_existing_count
            ImportedUsernames    = @($Data.imported_usernames)
            Enabled              = [bool]$Data.enabled
            TotalAccounts        = [int]$Data.total_accounts
        }
    }
}
