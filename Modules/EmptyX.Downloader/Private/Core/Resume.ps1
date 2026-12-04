# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Resume.ps1 :: Download Resume & Retry System                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Internal State Management
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()
# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLPartialDownloads = @{}
$Script:DLRetryPolicy = $null

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLPartialPath {
    <#
    .SYNOPSIS
        Returns the path to partial downloads tracking file.
    #>
    $ConfigDir = Split-Path (Get-DLConfig -Key "HistoryPath") -Parent
    return Join-Path $ConfigDir "partial_downloads.json"
}

function Export-DLPartialDownloads {
    <#
    .SYNOPSIS
        Persists partial download state to disk.
    #>
    $Path = Get-DLPartialPath
    $Script:DLPartialDownloads | ConvertTo-Json -Depth 10 | Set-Content -Path $Path -Encoding UTF8
}

function Restore-DLPartialDownloads {
    <#
    .SYNOPSIS
        Loads partial download state from disk.
    #>
    $Path = Get-DLPartialPath

    if (Test-Path $Path) {
        try {
            $Script:DLPartialDownloads = Get-Content -Path $Path -Raw | ConvertFrom-Json -AsHashtable
        }
        catch {
            $Script:DLPartialDownloads = @{}
        }
    }
    else {
        $Script:DLPartialDownloads = @{}
    }
}

function Get-DLRetryPolicy {
    <#
    .SYNOPSIS
        Returns the current retry policy.
    #>
    if (-not $Script:DLRetryPolicy) {
        $Script:DLRetryPolicy = @{
            MaxAttempts       = Get-DLConfig -Key "RetryCount"
            InitialDelay      = Get-DLConfig -Key "RetryDelay"
            BackoffMultiplier = 2
            RetryableErrors   = @(
                "NetworkError",
                "RateLimited",
                "Timeout",
                "HTTP Error 429",
                "HTTP Error 503",
                "Connection reset"
            )
        }
    }
    return $Script:DLRetryPolicy
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Register-DLPartial {
    <#
    .SYNOPSIS
        Registers a download as in-progress for resume capability.
    .DESCRIPTION
        Called when starting a download. Saves state so interrupted downloads
        can be resumed later.
    .PARAMETER Url
        URL being downloaded.
    .PARAMETER Platform
        Platform name.
    .PARAMETER VideoId
        Platform-specific video ID.
    .PARAMETER OutputPath
        Target output path.
    .PARAMETER Options
        Download options hashtable.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Url,

        [Parameter(Mandatory)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [Parameter(Mandatory)]
        [string]$VideoId,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [hashtable]$Options = @{}
    )

    $Key = "$Platform`:$VideoId"

    $Script:DLPartialDownloads[$Key] = @{
        Url        = $Url
        Platform   = $Platform
        VideoId    = $VideoId
        OutputPath = $OutputPath
        Options    = $Options
        StartedAt  = (Get-Date).ToString("o")
        Attempts   = 0
        LastError  = $null
    }

    Export-DLPartialDownloads
}

function Complete-DLPartial {
    <#
    .SYNOPSIS
        Marks a partial download as complete, removing it from tracking.
    .PARAMETER Platform
        Platform name.
    .PARAMETER VideoId
        Platform-specific video ID.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [Parameter(Mandatory)]
        [string]$VideoId
    )

    $Key = "$Platform`:$VideoId"

    if ($Script:DLPartialDownloads.ContainsKey($Key)) {
        $Script:DLPartialDownloads.Remove($Key)
        Export-DLPartialDownloads
    }
}

function Get-DLPartial {
    <#
    .SYNOPSIS
        Gets list of interrupted/partial downloads that can be resumed.
    .DESCRIPTION
        Returns downloads that were started but not completed.
    .EXAMPLE
        Get-DLPartial
    .EXAMPLE
        Get-DLPartial | Resume-DLDownload
    #>
    [CmdletBinding()]
    param()

    Restore-DLPartialDownloads

    $Results = [System.Collections.Generic.List[object]]::new()
    foreach ($Key in $Script:DLPartialDownloads.Keys) {
        $Item = $Script:DLPartialDownloads[$Key]
        $Results.Add([PSCustomObject]@{
                Platform   = $Item.Platform
                VideoId    = $Item.VideoId
                Url        = $Item.Url
                OutputPath = $Item.OutputPath
                StartedAt  = $Item.StartedAt
                Attempts   = $Item.Attempts
                LastError  = $Item.LastError
            })
    }

    return $Results
}

function Resume-DLDownload {
    <#
    .SYNOPSIS
        Resumes interrupted downloads.
    .DESCRIPTION
        Attempts to resume partial downloads across supported platforms
        (Instagram, MissAV, LeakGallery).
    .PARAMETER Platform
        Filter by platform.
    .PARAMETER All
        Resume all partial downloads.
    .EXAMPLE
        Resume-DLDownload -All
        # Resumes all partial downloads
    .EXAMPLE
        Get-DLPartial | Where-Object Platform -eq "Instagram" | Resume-DLDownload
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Platform,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$VideoId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Url,

        [switch]$All
    )

    begin {
        $ToResume = [System.Collections.Generic.List[object]]::new()
    }

    process {
        if ($All) {
            Restore-DLPartialDownloads
            foreach ($Key in $Script:DLPartialDownloads.Keys) {
                $ToResume.Add($Script:DLPartialDownloads[$Key])
            }
        }
        elseif ($Url) {
            $ToResume.Add(@{
                    Platform = $Platform
                    VideoId  = $VideoId
                    Url      = $Url
                })
        }
    }

    end {
        if ($ToResume.Count -eq 0) {
            Write-Host "No downloads to resume. Use Get-DLPartial to see partial downloads." -ForegroundColor Yellow
            return
        }

        Write-Host "`n󰑖 Resuming $($ToResume.Count) download(s)..." -ForegroundColor Cyan

        $RetryPolicy = Get-DLRetryPolicy
        $Succeeded = 0
        $Failed = 0
        $Failures = [System.Collections.Generic.List[object]]::new()

        foreach ($Item in $ToResume) {
            $Key = "$($Item.Platform)`:$($Item.VideoId)"
            $Attempts = 0
            $Success = $false
            $Delay = $RetryPolicy.InitialDelay

            while ($Attempts -lt $RetryPolicy.MaxAttempts -and -not $Success) {
                $Attempts++

                Write-Host "  ↻ Attempt $Attempts/$($RetryPolicy.MaxAttempts): $($Item.Url)" -ForegroundColor Yellow

                try {
                    switch ($Item.Platform) {
                        "Instagram" {
                            $Result = Get-Instagram -Target $Item.Url -PassThru
                            if ($Result -and $Result.Success) {
                                $Success = $true
                                Complete-DLPartial -Platform $Item.Platform -VideoId $Item.VideoId
                            }
                        }
                        "MissAV" {
                            $Result = Get-MissAV -Target $Item.Url -Force -PassThru
                            if ($Result -and ($Result | Where-Object { $_.Status -in @("Success", "Skipped") })) {
                                $Success = $true
                                Complete-DLPartial -Platform $Item.Platform -VideoId $Item.VideoId
                            }
                        }
                        "LeakGallery" {
                            $Result = Get-LeakGallery -Target $Item.Url -PassThru
                            if ($Result -and ($Result | Where-Object { $_.Status -eq "Success" })) {
                                $Success = $true
                                Complete-DLPartial -Platform $Item.Platform -VideoId $Item.VideoId
                            }
                        }
                        default {
                            throw "Resume not implemented for $($Item.Platform)"
                        }
                    }
                }
                catch {
                    $ErrorMsg = $_.Exception.Message

                    # Check if error is retryable
                    $IsRetryable = $false
                    foreach ($Pattern in $RetryPolicy.RetryableErrors) {
                        if ($ErrorMsg -match $Pattern) {
                            $IsRetryable = $true
                            break
                        }
                    }

                    if ($IsRetryable -and $Attempts -lt $RetryPolicy.MaxAttempts) {
                        Write-Host "    󰀦 Retryable error, waiting ${Delay}s..." -ForegroundColor DarkYellow
                        Start-Sleep -Seconds $Delay
                        $Delay = $Delay * $RetryPolicy.BackoffMultiplier
                    }
                    else {
                        # Update partial with error
                        if ($Script:DLPartialDownloads.ContainsKey($Key)) {
                            $Script:DLPartialDownloads[$Key].Attempts = $Attempts
                            $Script:DLPartialDownloads[$Key].LastError = $ErrorMsg
                            Export-DLPartialDownloads
                        }
                        Write-Warning "[Resume] Failed item '$($Item.Url)': $ErrorMsg"
                        $Failures.Add([PSCustomObject]@{
                            Platform = $Item.Platform
                            VideoId  = $Item.VideoId
                            Url      = $Item.Url
                            Error    = $ErrorMsg
                        })
                        break
                    }
                }
            }

            if ($Success) {
                Write-Host "  󰄬 Resumed: $($Item.Url)" -ForegroundColor Cyan
                $Succeeded++
            }
            else {
                Write-Host "  󰅚 Failed after $Attempts attempts: $($Item.Url)" -ForegroundColor Magenta
                $Failed++
            }
        }

        Write-Host ""
        Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor DarkGray
        Write-Host "󰄪 Resume Complete: $Succeeded succeeded, $Failed failed" -ForegroundColor Cyan
        return [PSCustomObject]@{
            Resumed  = $Succeeded
            Failed   = $Failed
            Failures = @($Failures)
        }
    }
}

function Clear-DLPartial {
    <#
    .SYNOPSIS
        Clears partial download tracking.
    .DESCRIPTION
        Removes partial download records without resuming them.
    .PARAMETER Force
        Skip confirmation.
    .EXAMPLE
        Clear-DLPartial -Force
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$Force
    )

    Restore-DLPartialDownloads
    $Count = $Script:DLPartialDownloads.Count

    if ($Count -eq 0) {
        Write-Host "No partial downloads to clear." -ForegroundColor Yellow
        return
    }

    $Confirmed = $Force -or $PSCmdlet.ShouldProcess(
        "Clear $Count partial download record(s)",
        "This will remove tracking for interrupted downloads. You can re-add them manually.",
        "Clear Partial Downloads"
    )

    if ($Confirmed) {
        $Script:DLPartialDownloads = @{}
        Export-DLPartialDownloads
        Write-Host "✓ Cleared $Count partial download record(s)." -ForegroundColor Green
    }
}

# Initialize on load
Restore-DLPartialDownloads
