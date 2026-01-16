# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  InstagramEngine.ps1 :: Hybrid Instagram Download Engine                     ║
# ║  Uses gallery-dl (primary) + instaloader (stories/highlights)                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# Note: Helpers (Test-IGPrerequisites, Get-IGUsernameFromInput, Get-IGOutputPath)
# require IGHelpers.ps1 to be loaded.

# ─────────────────────────────────────────────────────────────────────────────
# CORE: Download Profile using gallery-dl
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-IGDownloadGalleryDL {
    param(
        [Parameter(Mandatory)][string]$Username,
        [Parameter(Mandatory)][string]$OutputPath,
        [string]$CookiesPath,
        [switch]$EmergencyMode,
        [switch]$SmartUpdate,
        [switch]$Stitch
    )

    # Build gallery-dl arguments
    $GalleryArgs = [System.Collections.Generic.List[string]]::new()
    
    # User-Agent Strategy: Context-Aware
    # Fix for Soft Ban: Use STATIC User-Agent if cookies are present to match session fingerprint.
    # Random headers with fixed cookies = "Session Hijacking" flag.
    
    $UserAgent = $null
    
    if ($CookiesPath -and (Test-Path $CookiesPath)) {
        # AUTHENTICATED: Use static Chrome/Windows UA
        # This reduces risk of "New Login" or "Hijacked Session" flags
        $UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        Write-Verbose "[Instagram] Authenticated Mode: Using STATIC User-Agent to prevent fingerprint mismatch"
    }
    else {
        # ANONYMOUS: Use Random UA (Chameleon Protocol)
        $UserAgent = Get-IGRandomUserAgent
        Write-Verbose "[Instagram] Anonymous Mode: Using RANDOM User-Agent"
    }

    $GalleryArgs.AddRange([string[]]@(
            "https://www.instagram.com/$Username/",
            "-d", "`"$OutputPath`"",  # Quote path for spaces (Lesson 017)
            "--write-metadata",
            "--no-skip",
            "--sleep", "5.0-12.0",   # baseline micro-pacing (random 5-12 seconds)
            "--user-agent", "`"$UserAgent`"" # Chameleon Protocol - quoted for spaces
        ))

    # Emergency Bucket Mode: Add extra delay if orchestrator detected danger
    if ($EmergencyMode) {
        # Enforce 5 minute pause every 10 requests (approx)
        $GalleryArgs.AddRange([string[]]@("--sleep-request", "300"))
        $IconShield = [char]0xF132  # nf-fa-shield
        if (Get-Command Write-SereneLog -ErrorAction SilentlyContinue) {
            Write-SereneLog -Message "Emergency Safety Active: Increasing request cooldowns" -Style Warning -Icon $IconShield
        }
    }

    # Smart Update: Limit check to recent posts for safety
    if ($SmartUpdate) {
        # Only check the latest 20 posts
        # This prevents full profile scanning and reduces ban risk significantly
        $GalleryArgs.AddRange([string[]]@("--range", "1-20"))
        $IconBrain = [char]0xF5DC  # nf-mdi-brain
        if (Get-Command Write-SereneLog -ErrorAction SilentlyContinue) {
            Write-SereneLog -Message "Smart Update: Checking only recent posts" -Style Muted -Icon $IconBrain
        }
    }

    # Auth: Cookies (Priority) vs Legacy Session
    if ($CookiesPath -and (Test-Path $CookiesPath)) {
        $GalleryArgs.AddRange([string[]]@("--cookies", $CookiesPath))
        Write-Verbose "[Instagram] Using cookies from file: $CookiesPath"
    }
    else {
        # Fallback to legacy SessionManager
        try {
            $AuthArgs = [IGSessionManager]::GetGalleryDLArgs()
            if ($AuthArgs.cookies) {
                $GalleryArgs.AddRange([string[]]@("--cookies", $AuthArgs.cookies))
                Write-Verbose "[Instagram] Using legacy firefox/chrome cookies"
            }
        }
        catch {
            Write-Verbose "[Instagram] SessionManager unavailable, proceeding anonymously"
        }
    }

    Write-Verbose "[Instagram] Executing: gallery-dl $($GalleryArgs -join ' ')"

    $TmpOut = [System.IO.Path]::GetTempFileName()
    $TmpErr = [System.IO.Path]::GetTempFileName()

    try {
        # Start gallery-dl asynchronously (completely silent, no activity message)
        $Process = Start-Process -FilePath "gallery-dl" -ArgumentList $GalleryArgs -NoNewWindow -PassThru `
            -RedirectStandardOutput $TmpOut -RedirectStandardError $TmpErr

        # Track progress while process runs
        $StartTime = Get-Date
        $LastFileCount = 0
        $FileCountPattern = '\.(jpg|jpeg|png|gif|mp4|webp|heic)$'
        
        # Polling loop: update EXVS progress bar
        while (-not $Process.HasExited) {
            Start-Sleep -Milliseconds 500
            
            # Read current stdout to count downloaded files
            $Output = Get-Content -Path $TmpOut -ErrorAction SilentlyContinue
            if ($Output) {
                # Count lines that mention media file extensions (gallery-dl output format)
                $CurrentCount = ($Output | Where-Object { $_ -match $FileCountPattern }).Count
                
                if ($CurrentCount -ne $LastFileCount) {
                    $Elapsed = [int]((Get-Date) - $StartTime).TotalSeconds
                    
                    # Use EXVS Write-SereneProgress if available (beautiful gradient bar)
                    if (Get-Command Write-SereneProgress -ErrorAction SilentlyContinue) {
                        # EXVS progress: Current, Total, Label only
                        Write-SereneProgress -Current $CurrentCount -Total 100 -Label "@$Username ($CurrentCount files)" -Color "auto"
                    }
                    else {
                        # Fallback: minimal progress indicator  
                        $ElapsedStr = "{0:mm}:{0:ss}" -f [timespan]::FromSeconds($Elapsed)
                        $IconDL = [char]0xF019  # nf-fa-download
                        Write-Host "`r  $IconDL  @$Username  $CurrentCount files  $ElapsedStr" -NoNewline
                    }
                    
                    $LastFileCount = $CurrentCount
                }
            }
        }
        
        # Finalize progress display (newline)
        Write-Host ""

        $StdOut = Get-Content -Path $TmpOut -Raw -ErrorAction SilentlyContinue
        $StdErr = Get-Content -Path $TmpErr -Raw -ErrorAction SilentlyContinue

        # Output to console if verbose
        if ($StdOut) { Write-Verbose "[gallery-dl] $StdOut" }
        if ($StdErr) { Write-Verbose "[gallery-dl ERR] $StdErr" }

        # Post-Process: Stitching (Stories)
        if ($Stitch) {
            if (Get-Command Join-MediaSegments -ErrorAction SilentlyContinue) {
                # For Instagram, it's safer to check subfolders or recent files
                Write-SereneLog -Message "Stitching Instagram Stories..." -Style Muted
                 
                # Heuristic: Find files modified in the last 10 minutes
                # Often gallery-dl saves to <Output>/stories/ or similar depending on config.
                # We'll scan recursively from OutputPath
                 
                $RecentFiles = Get-ChildItem -Path $OutputPath -Filter "*.mp4" -Recurse | 
                Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-15) } |
                Sort-Object LastWriteTime
                 
                if ($RecentFiles.Count -ge 2) {
                    # We might want to group by 'Story' vs 'Post' if folder structure exists.
                    # For MVP V1: Stitch EVERYTHING recent into one Daily Dump.
                    $StitchedName = Join-Path -Path $OutputPath -ChildPath "$($Username)_DailyDump_$(Get-Date -Format 'yyyyMMdd_HHmm').mp4"
                    Join-MediaSegments -Segments $RecentFiles.FullName -OutputPath $StitchedName
                }
            }
        }

        # Check for Rate Limits
        $ErrorType = "General"
        if ($StdErr -match "429|rate.limit|too.many.requests|forbidden|401") {
            $ErrorType = "RateLimit"
            Write-Warning "[Instagram] Potential Rate Limit/Soft Ban detected!"

            # Context B: Safety Strike
            if (Get-Command New-SafetyStrike -ErrorAction SilentlyContinue) {
                New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "gallery-dl: $StdErr"
            }
        }

        return @{
            Success   = ($Process.ExitCode -eq 0)
            ExitCode  = $Process.ExitCode
            Tool      = "gallery-dl"
            ErrorType = $ErrorType
            Error     = if ($Process.ExitCode -ne 0) { $StdErr } else { $null }
        }
    }
    catch {
        return @{
            Success  = $false
            ExitCode = -1
            Error    = $_.Exception.Message
            Tool     = "gallery-dl"
        }
    }
    finally {
        # Small delay to let process release file handles
        Start-Sleep -Milliseconds 200
        if (Test-Path $TmpOut) { Remove-Item $TmpOut -Force -ErrorAction SilentlyContinue }
        if (Test-Path $TmpErr) { Remove-Item $TmpErr -Force -ErrorAction SilentlyContinue }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# CORE: Download Stories/Highlights using instaloader
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-IGDownloadInstaloader {
    param(
        [Parameter(Mandatory)][string]$Username,
        [Parameter(Mandatory)][string]$OutputPath,
        [switch]$Stories,
        [switch]$Highlights,
        [string]$CookiesPath
    )

    # Prerequisite Check
    if (-not (Get-Command "instaloader" -ErrorAction SilentlyContinue)) {
        return @{ Success = $false; Error = "Instaloader not found" }
    }

    $LegacyArgs = $null

    # Cookie Auth
    if ($CookiesPath -and (Test-Path $CookiesPath)) {
        # Use '--load-cookies FILESPEC'
        $LegacyArgs = @("--load-cookies", $CookiesPath)
    }
    else {
        # Fallback
        try {
            $AuthHash = [IGSessionManager]::GetInstaloaderArgs()
            if ($AuthHash."load-cookies") {
                $LegacyArgs = @("--load-cookies", $AuthHash."load-cookies")
            }
        }
        catch { Write-Verbose "Legacy auth ignored" }
    }

    $InstaArgs = [System.Collections.Generic.List[string]]::new()
    $InstaArgs.AddRange([string[]]@(
            "--no-videos", "--no-pictures", "--no-metadata-json", # Disable posts (we use gallery-dl)
            "--dirname-pattern=$OutputPath"
        ))

    if ($Stories) {
        $InstaArgs.Add("--stories")
    }

    if ($Highlights) {
        $InstaArgs.Add("--highlights")
    }

    if ($LegacyArgs) {
        $InstaArgs.AddRange([string[]]$LegacyArgs)
    }

    $InstaArgs.Add($Username)

    Write-Verbose "[Instagram] Executing: instaloader $($InstaArgs -join ' ')"

    # Visual Activity Indicator
    if (Get-Command Write-DLActivity -ErrorAction SilentlyContinue) {
        Write-DLActivity -Message "Fetching Stories/Highlights via instaloader..." -Type Fetching
    }

    $TmpOut = [System.IO.Path]::GetTempFileName()
    $TmpErr = [System.IO.Path]::GetTempFileName()

    try {
        $Process = Start-Process -FilePath "instaloader" -ArgumentList $InstaArgs -NoNewWindow -PassThru -Wait `
            -RedirectStandardOutput $TmpOut -RedirectStandardError $TmpErr

        $StdOut = Get-Content -Path $TmpOut -Raw -ErrorAction SilentlyContinue
        $StdErr = Get-Content -Path $TmpErr -Raw -ErrorAction SilentlyContinue

        if ($StdOut) { Write-Verbose "[instaloader] $StdOut" }
        if ($StdErr) { Write-Verbose "[instaloader ERR] $StdErr" }

        $ErrorType = "General"
        if ($StdErr -match "429|rate.limit|too.many.requests|forbidden|401") {
            $ErrorType = "RateLimit"
            Write-Warning "[Instagram] Potential Rate Limit/Soft Ban detected!"

            # Context B: Safety Strike
            if (Get-Command New-SafetyStrike -ErrorAction SilentlyContinue) {
                New-SafetyStrike -Platform "Instagram" -Type "SoftBan" -Reason "instaloader: $StdErr"
            }
        }

        return @{
            Success   = ($Process.ExitCode -eq 0)
            ExitCode  = $Process.ExitCode
            Tool      = "instaloader"
            ErrorType = $ErrorType
            Error     = if ($Process.ExitCode -ne 0) { $StdErr } else { $null }
        }
    }
    catch {
        return @{
            Success  = $false
            ExitCode = -1
            Error    = $_.Exception.Message
            Tool     = "instaloader"
        }
    }
    finally {
        if (Test-Path $TmpOut) { Remove-Item $TmpOut -Force }
        if (Test-Path $TmpErr) { Remove-Item $TmpErr -Force }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# FACADE: Main Download Orchestrator
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-IGDownload {
    param(
        [Parameter(Mandatory)][string]$Username,
        [Parameter(Mandatory)][string]$OutputPath,
        [switch]$IncludeStories,
        [switch]$IncludeHighlights,
        [string]$CookiesPath,
        [switch]$EmergencyMode,
        [switch]$SmartUpdate,
        [switch]$Stitch
    )

    # Resolve Cookies from Config if not provided
    if (-not $CookiesPath) {
        $CookiesPath = Get-DLConfig -Key "InstagramCookiePath"
    }

    $Results = @{
        Username   = $Username
        Posts      = $null
        Stories    = $null
        Highlights = $null
        Success    = $false
    }

    # Silent mode: no download message (clean design)
    $PostsResult = Invoke-IGDownloadGalleryDL -Username $Username -OutputPath $OutputPath -CookiesPath $CookiesPath -EmergencyMode:$EmergencyMode -SmartUpdate:$SmartUpdate
    $Results.Posts = $PostsResult

    if ($PostsResult.Success) {
        $Results.Success = $true
    }

    if ($IncludeStories -or $IncludeHighlights) {
        Write-DLProgress -Message "Fetching Stories/Highlights via instaloader..." -Type Downloading

        $StoryResult = Invoke-IGDownloadInstaloader `
            -Username $Username `
            -OutputPath $OutputPath `
            -Stories:$IncludeStories `
            -Highlights:$IncludeHighlights `
            -CookiesPath $CookiesPath

        $Results.Stories = $StoryResult

        if (-not $StoryResult.Success) {
            Write-Warning "[Instagram] Stories/Highlights download failed: $($StoryResult.Error)"
        }
    }

    return $Results
}

# ─────────────────────────────────────────────────────────────────────────────
# INTERNAL: INVOKE-INSTAGRAMDOWNLOAD (For Registry Dispatch)
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-InstagramDownload {
    <#
    .SYNOPSIS
        Internal handler for registry dispatch.
    #>
    param([hashtable]$Options)

    $Params = @{
        Username   = (Get-IGUsernameFromInput $Options.Url)
        OutputPath = $Options.Output
    }

    if (-not $Params.Username) {
        throw "Could not extract username from URL: $($Options.Url)"
    }

    if ($Options.CookiesPath) {
        $Params.CookiesPath = $Options.CookiesPath
    }

    if ($Options.IncludeStories) {
        $Params.IncludeStories = $true
    }

    if ($Options.IncludeHighlights) {
        $Params.IncludeHighlights = $true
    }

    if ($Options.SmartUpdate) {
        $Params.SmartUpdate = $true
    }

    Invoke-IGDownload @Params
}

# ─────────────────────────────────────────────────────────────────────────────
# ENGINE REGISTRATION
# ─────────────────────────────────────────────────────────────────────────────
if (Get-Command Register-DLEngine -ErrorAction SilentlyContinue) {
    Register-DLEngine -Name "Instagram" -Domains @(
        "instagram.com",
        "www.instagram.com"
    ) -Description "Instagram downloader using gallery-dl" -Capabilities @{
        Posts      = $true
        Stories    = $true
        Highlights = $true
    } -Handler "Invoke-InstagramDownload"
}
