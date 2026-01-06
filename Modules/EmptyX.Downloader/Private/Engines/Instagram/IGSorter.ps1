# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  IGSorter.ps1 :: Instagram Post-Download File Sorter                         ║
# ║  Organizes downloaded media into Videos/ and Photos/ folders                 ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Uses Write-Host for user feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param()


# ─────────────────────────────────────────────────────────────────────────────
# CONFIGURATION
# ─────────────────────────────────────────────────────────────────────────────
$Script:IGMediaTypes = @{
    Videos = @('.mp4', '.mov', '.webm', '.avi', '.mkv')
    Photos = @('.jpg', '.jpeg', '.png', '.webp', '.gif', '.heic')
}

# ─────────────────────────────────────────────────────────────────────────────
# SORT-IGDOWNLOAD :: Main Sorting Function
# ─────────────────────────────────────────────────────────────────────────────
function Sort-IGDownload {
    <#
    .SYNOPSIS
        Sorts Instagram downloads into Videos/ and Photos/ folders.
    .DESCRIPTION
        After a download completes, this function organizes the flat file dump
        into clean subfolders based on file extension. JSON metadata files are
        moved to a hidden .metadata/ folder.
    .PARAMETER Path
        Path to the Instagram download folder (e.g., Downloads/Media/Instagram/username).
    .PARAMETER WhatIf
        Preview the sort operation without moving files.
    .EXAMPLE
        Sort-IGDownload -Path "C:\Users\firda\Downloads\Media\Instagram\maikasaito09"
    .EXAMPLE
        Sort-IGDownload -Path $OutputPath -WhatIf
        # Shows what would be moved without doing it
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path $_ -PathType Container })]
        [string]$Path
    )

    # Initialize counters
    $Stats = @{
        Videos   = 0
        Photos   = 0
        Metadata = 0
        Skipped  = 0
    }

    # Create destination folders if they don't exist
    $VideoFolder = Join-Path $Path "Videos"
    $PhotoFolder = Join-Path $Path "Photos"
    $MetadataFolder = Join-Path $Path ".metadata"

    # Get all files recursively (gallery-dl creates nested folders like instagram/username/)
    $Files = Get-ChildItem -Path $Path -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            # Exclude files already in our destination folders
            $_.DirectoryName -notmatch '\\(Videos|Photos|\.metadata)$'
        }

    if (-not $Files -or $Files.Count -eq 0) {
        Write-Verbose "[IGSorter] No files found in $Path"
        return $Stats
    }

    foreach ($File in $Files) {
        $Extension = $File.Extension.ToLower()
        $Destination = $null
        $Category = $null

        # Classify by extension
        if ($Extension -in $Script:IGMediaTypes.Videos) {
            $Destination = $VideoFolder
            $Category = "Videos"
        }
        elseif ($Extension -in $Script:IGMediaTypes.Photos) {
            $Destination = $PhotoFolder
            $Category = "Photos"
        }
        elseif ($Extension -eq '.json') {
            $Destination = $MetadataFolder
            $Category = "Metadata"
        }

        # Move file if we have a destination
        if ($Destination) {
            # Ensure folder exists
            if (-not (Test-Path $Destination)) {
                if ($PSCmdlet.ShouldProcess($Destination, "Create folder")) {
                    New-Item -Path $Destination -ItemType Directory -Force | Out-Null
                }
            }

            $DestPath = Join-Path $Destination $File.Name

            # Handle duplicates
            if (Test-Path $DestPath) {
                Write-Verbose "[IGSorter] File already exists, skipping: $($File.Name)"
                $Stats.Skipped++
                continue
            }

            if ($PSCmdlet.ShouldProcess($File.Name, "Move to $Category")) {
                try {
                    Move-Item -Path $File.FullName -Destination $DestPath -ErrorAction Stop
                    $Stats[$Category]++
                }
                catch {
                    Write-Warning "[IGSorter] Failed to move $($File.Name): $($_.Exception.Message)"
                    $Stats.Skipped++
                }
            }
        }
        else {
            # Unknown file type - leave in place
            $Stats.Skipped++
        }
    }

    return $Stats
}

# ─────────────────────────────────────────────────────────────────────────────
# GET-IGSORTREPORT :: Display Sort Summary
# ─────────────────────────────────────────────────────────────────────────────
function Get-IGSortReport {
    <#
    .SYNOPSIS
        Generates a formatted report of the sort operation.
    .PARAMETER Stats
        Hashtable with sort statistics from Sort-IGDownload.
    .PARAMETER Path
        The folder that was sorted.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Stats,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $Total = $Stats.Videos + $Stats.Photos + $Stats.Metadata

    if ($Total -eq 0) {
        return
    }

    # Build summary message
    $Parts = @()
    if ($Stats.Videos -gt 0) { $Parts += "$($Stats.Videos) video$(if($Stats.Videos -ne 1){'s'})" }
    if ($Stats.Photos -gt 0) { $Parts += "$($Stats.Photos) photo$(if($Stats.Photos -ne 1){'s'})" }

    $Summary = $Parts -join ", "

    Write-Host ""
    Write-Host "  📂 Sorted: $Summary" -ForegroundColor Green
}
