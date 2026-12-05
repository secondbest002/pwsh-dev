# ==============================================================================
#  ErrorGuide.ps1 :: Plain-English Error Taxonomy & Actionable Remediation
# ==============================================================================

function Get-DLErrorGuidance {
    <#
    .SYNOPSIS
        Maps a standardized downloader ErrorCategory code to a plain-English cause and exact fix.
    .PARAMETER ErrorCategory
        Normalized error category string (e.g. RATE_LIMITED, COOKIE_LOCKED, DISK_LOW).
    .EXAMPLE
        Get-DLErrorGuidance -ErrorCategory "COOKIE_LOCKED"
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [AllowEmptyString()]
        [string]$ErrorCategory = "EXECUTION_ERROR"
    )

    $Code = if ([string]::IsNullOrWhiteSpace($ErrorCategory)) {
        "EXECUTION_ERROR"
    }
    else {
        $ErrorCategory.Trim().ToUpperInvariant()
    }

    $Catalog = @{
        'AUTH_REQUIRED'       = @{
            PlainCause   = 'The site requires a logged-in session before this content can be downloaded.'
            SuggestedFix = 'Refresh your login with Set-IGAuth -Browser firefox or export a fresh cookies.txt file.'
        }
        'COOKIE_LOCKED'       = @{
            PlainCause   = 'Your browser cookie database is locked or encrypted by Windows Chromium.'
            SuggestedFix = 'Close Chrome/Edge completely or switch to a Firefox profile or exported cookies.txt via Set-IGAuth.'
        }
        'COOKIE_ACCESS_ERROR' = @{
            PlainCause   = 'PowerShell could not read the configured cookie file or browser profile.'
            SuggestedFix = 'Check your cookie path with Get-IGAuth (ig-status) and re-save it with Set-IGAuth.'
        }
        'RATE_LIMITED'        = @{
            PlainCause   = 'The website temporarily slowed down requests because too many items were fetched quickly.'
            SuggestedFix = 'Wait for the cooldown window to expire or retry using a slower preset such as -Preset Quick-Sync.'
        }
        'QUOTA_EXCEEDED'      = @{
            PlainCause   = 'Your daily safety download limit was reached to protect your account.'
            SuggestedFix = 'Wait until the daily quota resets or inspect remaining allowance with Get-SafetyQuota.'
        }
        'DISK_LOW'            = @{
            PlainCause   = 'Your destination drive does not have enough free disk space for this download.'
            SuggestedFix = 'Free up space on the target drive, pick another -Output folder, or adjust MinFreeSpaceGB via Set-DLConfig.'
        }
        'TOOL_MISSING'        = @{
            PlainCause   = 'A required helper program (such as ffmpeg, gallery-dl, or N_m3u8DL-RE) was not found.'
            SuggestedFix = 'Run Update-DLTools (dl-update) to repair the Python environment and verify helper binaries.'
        }
        'NETWORK_DNS'         = @{
            PlainCause   = 'The download domain could not be reached or DNS lookup failed.'
            SuggestedFix = 'Check your internet connection, retry with a different -DoHUrl, or pass a working -Proxy.'
        }
        'NOT_FOUND'           = @{
            PlainCause   = 'The target account, post, or video no longer exists or the link is mistyped.'
            SuggestedFix = 'Open the link in your browser to confirm it is still live and check for typos.'
        }
        'PRIVATE_ACCOUNT'     = @{
            PlainCause   = 'This account is private and not accessible with your current login session.'
            SuggestedFix = 'Make sure your logged-in account follows this profile and verify your session with Test-IGAuth.'
        }
        'INVALID_TARGET'      = @{
            PlainCause   = 'The provided target was blocked because it contains invalid characters or option flags.'
            SuggestedFix = 'Pass a clean URL or username without leading hyphens or line breaks.'
        }
        'UNSUPPORTED_ENGINE'  = @{
            PlainCause   = 'None of your registered downloaders (Instagram, MissAV, LeakGallery) recognizes this URL.'
            SuggestedFix = 'Verify the link domain or run Get-DLEngines to see supported sites.'
        }
        'ENGINE_FAILURE'      = @{
            PlainCause   = 'The downloader engine reported a failure while fetching this target.'
            SuggestedFix = 'Retry later with Resume-DLDownload -All or re-run the single link with -Verbose for details.'
        }
        'ENGINE_EXCEPTION'    = @{
            PlainCause   = 'An unexpected error interrupted the downloader before it finished.'
            SuggestedFix = 'Run Resume-DLDownload -All to retry failed items and check Update-DLTools (dl-update) if it repeats.'
        }
        'EXECUTION_ERROR'     = @{
            PlainCause   = 'The download command exited unexpectedly before completing.'
            SuggestedFix = 'Retry the command once; if it keeps failing, check your login, free space, and helper tools.'
        }
    }

    $Entry = if ($Catalog.ContainsKey($Code)) {
        $Catalog[$Code]
    }
    else {
        @{
            PlainCause   = "The downloader reported an unrecognized error category ('$Code')."
            SuggestedFix = 'Retry with Resume-DLDownload -All or re-run the target with -Verbose to inspect details.'
        }
    }

    return [PSCustomObject]@{
        ErrorCategory = $Code
        PlainCause    = $Entry.PlainCause
        SuggestedFix  = $Entry.SuggestedFix
    }
}
