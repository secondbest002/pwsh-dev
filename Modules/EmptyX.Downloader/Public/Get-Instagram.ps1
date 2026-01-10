# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Get-Instagram.ps1 :: Bulk Instagram Profile Downloader                      ║
# ║  Downloads all posts from an Instagram profile with EXVS visuals             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param()


function Get-Instagram {
    <#
    .SYNOPSIS
        Downloads all posts from an Instagram profile.
    .DESCRIPTION
        Bulk downloads Instagram profile content using a hybrid engine approach.
        Supports smart input detection - accepts profile URLs or usernames directly.
    .PARAMETER Target
        Instagram profile URL or username. Smart detection auto-extracts username.
    .PARAMETER Output
        Output directory. Defaults to config DefaultOutput/Instagram/<Username>/.
    .PARAMETER Cookies
        Path to cookies.txt file for authenticated downloads.
    .PARAMETER Stories
        Include stories in download (requires authentication).
    .PARAMETER Highlights
        Include highlights in download (requires authentication).
    .PARAMETER Force
        Bypass duplicate checks and re-download.
    .PARAMETER NoHistory
        Don't record this download in history.
    .EXAMPLE
        Get-Instagram "https://www.instagram.com/firdaus/"
        # Downloads all posts from @firdaus
    .EXAMPLE
        Get-Instagram "firdaus"
        # Downloads all posts (uses cookies from %APPDATA%\EmptyX\instagram_cookies.txt)
    #>
    [CmdletBinding()]
    [Alias("ig")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter({
                param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)

                # Suggest from history (accounts previously downloaded)
                $History = Get-DLHistory -Platform Instagram -ErrorAction SilentlyContinue
                if ($History) {
                    $History.VideoId | Select-Object -Unique | Where-Object { $_ -like "$wordToComplete*" } |
                    ForEach-Object {
                        [System.Management.Automation.CompletionResult]::new("$_", "$_", 'ParameterValue', "History")
                    }
                }
            })]
        [string]$Target,

        [string]$Output,

        [string]$Cookies,

        [switch]$Stories,

        [switch]$Highlights,

        [switch]$Force,

        [switch]$NoHistory,

        [switch]$NoSort,

        [switch]$PassThru,

        [switch]$EmergencyMode,

        [switch]$SmartUpdate,

        [switch]$Stitch
    )

    begin {
        # Check prerequisites (Helper from IGHelpers.ps1)
        $Prerequisites = Test-IGPrerequisites

        if (-not $Prerequisites.CanDownload) {
            Write-DLError -Message "gallery-dl is not installed" `
                -Hint "Install with: pip install gallery-dl"
            return
        }

        # Initialize Session Manager
        try {
            if ([System.Management.Automation.PSTypeName]::new('IGSessionManager').Type) {
                [IGSessionManager]::Initialize($Cookies)
            }
        }
        catch {
            Write-Warning "Session initialization failed: $_"
        }
    }

    process {
        # Smart Input Detection (Helper from IGHelpers.ps1)
        $Username = Get-IGUsernameFromInput -InputValue $Target

        if (-not $Username) {
            Write-DLError -Message "Could not parse Instagram target: $Target" `
                -Hint "Provide a profile URL (instagram.com/username) or just the username"
            return
        }

        # Minimal header (Clean Design - no clutter)
        Write-Host ""
        $IconIG = [char]0xF16D  # nf-fa-instagram
        Write-Host "  $IconIG " -NoNewline -ForegroundColor Magenta
        Write-Host "@$Username" -ForegroundColor White
        Write-Host ""

        # Check for duplicates in history
        if (-not $Force) {
            $ExistingRecord = Test-DLHistoryExists -Platform "Instagram" -VideoId $Username
            if ($ExistingRecord) {
                $PromptOnDuplicate = Get-DLConfig -Key "PromptOnDuplicate"

                if ($PromptOnDuplicate) {
                    $IconWarn = [char]0xF071  # nf-fa-exclamation_triangle
                    Write-SereneBox -Title "Duplicate Detected" -Icon $IconWarn -Style "yellow" -Content @(
                        "Profile: @$Username",
                        "Date:    $($ExistingRecord.DownloadedAt)",
                        "Path:    $($ExistingRecord.FilePath)"
                    )

                    $Response = Read-Host "`nRe-download anyway? [y/N]"
                    if ($Response -notmatch '^[Yy]') {
                        Write-SereneLog "Skipped." -Style Warning
                        return
                    }
                }
                else {
                    Write-Verbose "[Instagram] Skipping duplicate: $Username"
                    return
                }
            }
        }

        # Determine output path (Helper from IGHelpers.ps1)
        $OutputPath = Get-IGOutputPath -Username $Username -BasePath $Output

        # Verbose-only metadata (not shown by default)
        Write-Verbose "[Instagram] Output: $OutputPath"
        Write-Verbose "[Instagram] Quality: Original"

        # Execute download (Engine from InstagramEngine.ps1)
        # Note: We don't verify 'Invoke-IGDownload' exists because module load ensures it.
        $StartTime = Get-Date

        $Result = Invoke-IGDownload `
            -Username $Username `
            -OutputPath $OutputPath `
            -IncludeStories:$Stories `
            -IncludeHighlights:$Highlights `
            -CookiesPath $Cookies `
            -EmergencyMode:$EmergencyMode `
            -SmartUpdate:$SmartUpdate `
            -Stitch:$Stitch

        $Duration = (Get-Date) - $StartTime
        $DurationStr = "{0:mm}m {0:ss}s" -f $Duration

        if ($Result.Success) {
            # Sort files (Optional, silent)
            if (-not $NoSort) {
                if (Get-Command "Sort-IGDownload" -ErrorAction SilentlyContinue) {
                    try {
                        $SortStats = Sort-IGDownload -Path $OutputPath
                        Write-Verbose "[Instagram] Sorted: $($SortStats.Videos) videos, $($SortStats.Photos) photos"
                    }
                    catch {
                        Write-Verbose "Sorting failed: $_"
                    }
                }
            }

            # Count downloaded files and calculate total size
            $DownloadedFiles = Get-ChildItem -Path $OutputPath -Recurse -File -ErrorAction SilentlyContinue
            $FileCount = if ($DownloadedFiles) { $DownloadedFiles.Count } else { 0 }
            $TotalSize = if ($DownloadedFiles) { ($DownloadedFiles | Measure-Object -Property Length -Sum).Sum } else { 0 }

            # Record in history (suppress output)
            if (-not $NoHistory) {
                $null = Add-DLHistoryRecord -Platform "Instagram" -VideoId $Username `
                    -Url "https://www.instagram.com/$Username/" `
                    -Title "@$Username Profile" -FilePath $OutputPath -Metadata @{
                    FileCount = $FileCount
                    Duration  = $DurationStr
                    Tool      = $Result.Posts.Tool
                }
            }

            # Success message with trophy celebration
            Write-DLComplete -FilePath $OutputPath -FileCount $FileCount -TotalSize $TotalSize -Duration $DurationStr

            if ($PassThru) {
                Write-Output $Result
            }
            else {
                return $OutputPath
            }
        }
        else {
            $ErrorMsg = if ($Result.Posts.Error) { $Result.Posts.Error } else { "Download failed" }
            Write-DLError -Message $ErrorMsg -Hint "Check your internet connection or try with cookies for private profiles"

            if ($PassThru) {
                Write-Output $Result
            }
        }
    }
}
