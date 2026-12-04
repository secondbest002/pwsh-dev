function Manage-LGWatchlist {
    <#
    .SYNOPSIS
        Manages the LeakGallery creator watchlist (%APPDATA%\EmptyX\Downloader\lg_watchlist.json).
    .DESCRIPTION
        Supports adding, removing, enabling, disabling, tagging, importing from text files,
        and listing tracked LeakGallery creators using atomic JSON writes.
    .EXAMPLE
        lg-watch -Add "arikytsya" -Type Videos -Tag favorites
    .EXAMPLE
        lg-watch -List
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    [Alias("lg-watch")]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("List", "Add", "Remove", "Enable", "Disable", "Tag", "Import", "Audit", "Prune")]
        [string]$Action = "List",

        [Parameter(Position = 1)]
        [string]$Creator,

        [string]$Add,
        [string]$Remove,
        [switch]$List,
        [string]$Enable,
        [string]$Disable,

        [ValidateSet("All", "Photos", "Videos")]
        [string]$Type = "All",

        [Alias("Tags")]
        [string[]]$Tag,

        [string]$ImportFile,
        [switch]$IncludeDisabled,
        [string]$WatchlistPath,
        [int]$MaxFailures = 3,
        [switch]$Delete,
        [switch]$PassThru
    )

    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Initialize-DLPython | Out-Null
    }
    if (-not $Script:DLPythonPath -or -not (Test-Path $Script:DLPythonPath)) {
        Write-Error "[LeakGallery] Python virtual environment could not be initialized."
        return $null
    }

    $ModuleRoot = if ($Script:DLModuleRoot) { $Script:DLModuleRoot } else { Split-Path $PSScriptRoot -Parent }
    $WatchScript = Join-Path $ModuleRoot "Private\Engines\LeakGallery\lg_watchlist.py"
    if (-not (Test-Path $WatchScript -PathType Leaf)) {
        Write-Error "[LeakGallery] Watchlist script not found at: $WatchScript"
        return $null
    }

    # Resolve convenient shorthand parameters into Action + Creator
    if ($Add) { $Action = "Add"; $Creator = $Add }
    elseif ($Remove) { $Action = "Remove"; $Creator = $Remove }
    elseif ($Enable) { $Action = "Enable"; $Creator = $Enable }
    elseif ($Disable) { $Action = "Disable"; $Creator = $Disable }
    elseif ($ImportFile) { $Action = "Import" }
    elseif ($List) { $Action = "List" }

    $CliArgs = [System.Collections.Generic.List[string]]::new()
    $CliArgs.Add($WatchScript)
    if ($WatchlistPath) {
        $CliArgs.Add("--watchlist"); $CliArgs.Add($WatchlistPath)
    }

    switch ($Action) {
        "List" {
            $CliArgs.Add("list")
            if ($IncludeDisabled) { $CliArgs.Add("--include-disabled") }
            foreach ($t in $Tag) {
                if ($t) { $CliArgs.Add("--tag"); $CliArgs.Add($t) }
            }
        }
        "Add" {
            if (-not $Creator) { Write-Error "[LeakGallery] -Creator or -Add is required."; return $null }
            $CliArgs.Add("add")
            $CliArgs.Add("--type"); $CliArgs.Add($Type)
            foreach ($t in $Tag) {
                if ($t) { $CliArgs.Add("--tag"); $CliArgs.Add($t) }
            }
            $CliArgs.Add("--"); $CliArgs.Add($Creator)
        }
        "Remove" {
            if (-not $Creator) { Write-Error "[LeakGallery] -Creator or -Remove is required."; return $null }
            $CliArgs.Add("remove"); $CliArgs.Add("--"); $CliArgs.Add($Creator)
        }
        "Enable" {
            if (-not $Creator) { Write-Error "[LeakGallery] -Creator or -Enable is required."; return $null }
            $CliArgs.Add("enable"); $CliArgs.Add("--"); $CliArgs.Add($Creator)
        }
        "Disable" {
            if (-not $Creator) { Write-Error "[LeakGallery] -Creator or -Disable is required."; return $null }
            $CliArgs.Add("disable"); $CliArgs.Add("--"); $CliArgs.Add($Creator)
        }
        "Tag" {
            if (-not $Creator) { Write-Error "[LeakGallery] -Creator is required for Tag action."; return $null }
            $CliArgs.Add("tag")
            foreach ($t in $Tag) {
                if ($t) { $CliArgs.Add("--tag"); $CliArgs.Add($t) }
            }
            $CliArgs.Add("--"); $CliArgs.Add($Creator)
        }
        "Import" {
            if (-not $ImportFile -or -not (Test-Path $ImportFile -PathType Leaf)) {
                Write-Error "[LeakGallery] Valid -ImportFile path is required."
                return $null
            }
            $CliArgs.Add("import")
            $CliArgs.Add("--type"); $CliArgs.Add($Type)
            foreach ($t in $Tag) {
                if ($t) { $CliArgs.Add("--tag"); $CliArgs.Add($t) }
            }
            $CliArgs.Add("--"); $CliArgs.Add($ImportFile)
        }
        "Audit" {
            $CliArgs.Add("audit")
            $CliArgs.Add("--max-failures"); $CliArgs.Add($MaxFailures.ToString())
        }
        "Prune" {
            $CliArgs.Add("prune")
            $CliArgs.Add("--max-failures"); $CliArgs.Add($MaxFailures.ToString())
            if ($Delete) { $CliArgs.Add("--remove") }
            if (-not $PSCmdlet.ShouldProcess(($WatchlistPath ?? "lg_watchlist.json"), "Prune LeakGallery watchlist (MaxFailures=$MaxFailures, Delete=$Delete)")) {
                $CliArgs.Add("--dry-run")
            }
        }
    }

    $Raw = & $Script:DLPythonPath @CliArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[LeakGallery] Watchlist command failed with exit code $LASTEXITCODE."
        return $null
    }

    $Parsed = ($Raw -join "`n") | ConvertFrom-Json
    if ($Action -eq "List") {
        return @($Parsed.entries)
    }
    if ($PassThru) {
        return $Parsed
    }
    if ($Parsed.ok) {
        Write-Host "[LeakGallery] Watchlist '$Action' completed." -ForegroundColor Green
    }
    else {
        Write-Warning "[LeakGallery] Watchlist '$Action' did not match any entry."
    }
}
