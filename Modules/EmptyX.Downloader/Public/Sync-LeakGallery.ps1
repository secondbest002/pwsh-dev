function Sync-LeakGallery {
    <#
    .SYNOPSIS
        Incrementally syncs enabled LeakGallery watchlist creators (oldest-synced first).
    .DESCRIPTION
        Selects enabled creators from lg_watchlist.json ordered oldest-first, invokes
        Get-LeakGallery with -SmartUpdate and -AbortAfter, and updates last_synced_at
        or error tracking state after each creator.
    .EXAMPLE
        lg-sync -Tag favorites -MaxAccounts 5
    .EXAMPLE
        Sync-LeakGallery -DryRun
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias("lg-sync")]
    param(
        [string[]]$Tag,

        [ValidateRange(0, 500)]
        [int]$MaxAccounts = 0,

        [ValidateRange(1, 100)]
        [int]$AbortAfter = 5,

        [ValidateRange(1, 100)]
        [int]$MaxPages = 5,

        [ValidateRange(1, 32)]
        [int]$Threads = 4,

        [double]$JitterSeconds = 0,

        [string]$Output,
        [string]$WatchlistPath,
        [switch]$DryRun,
        [switch]$SplitByType,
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

    $ListArgs = [System.Collections.Generic.List[string]]::new()
    $ListArgs.Add($WatchScript)
    if ($WatchlistPath) { $ListArgs.Add("--watchlist"); $ListArgs.Add($WatchlistPath) }
    $ListArgs.Add("list")
    foreach ($t in $Tag) {
        if ($t) { $ListArgs.Add("--tag"); $ListArgs.Add($t) }
    }
    if ($MaxAccounts -gt 0) {
        $ListArgs.Add("--max-accounts"); $ListArgs.Add($MaxAccounts.ToString())
    }

    $RawList = & $Script:DLPythonPath @ListArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[LeakGallery] Failed to read watchlist."
        return $null
    }

    $Parsed = ($RawList -join "`n") | ConvertFrom-Json
    $Entries = @($Parsed.entries)
    if ($Entries.Count -eq 0) {
        Write-Host "[LeakGallery] No enabled watchlist creators matched." -ForegroundColor Yellow
        return @()
    }

    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()
    for ($i = 0; $i -lt $Entries.Count; $i++) {
        $Entry = $Entries[$i]
        $Creator = $Entry.creator
        $MediaType = if ($Entry.type) { $Entry.type } else { "All" }

        $CallParams = @{
            Target      = $Creator
            Type        = $MediaType
            Sort        = "MostRecent"
            MaxPages    = $MaxPages
            SmartUpdate = $true
            AbortAfter  = $AbortAfter
            Info        = [bool]$DryRun
            SplitByType = [bool]$SplitByType
            PassThru    = $true
        }
        if ($PSBoundParameters.ContainsKey('Threads')) { $CallParams["Threads"] = $Threads }
        if ($Output) { $CallParams["Output"] = $Output }

        $Res = @(Get-LeakGallery @CallParams) | Select-Object -First 1
        if ($Res) {
            $Results.Add($Res)
        }

        if (-not $DryRun) {
            $UpdateArgs = [System.Collections.Generic.List[string]]::new()
            $UpdateArgs.Add($WatchScript)
            if ($WatchlistPath) { $UpdateArgs.Add("--watchlist"); $UpdateArgs.Add($WatchlistPath) }

            if ($Res -and ($Res.Status -in @("Success", "PartialSuccess"))) {
                $UpdateArgs.Add("mark-synced")
                $UpdateArgs.Add("--items")
                $UpdateArgs.Add(([int]($Res.TotalDownloaded ?? 0)).ToString())
                $UpdateArgs.Add("--")
                $UpdateArgs.Add($Creator)
            }
            else {
                $ErrMsg = if ($Res -and $Res.Error) { "$($Res.Error)" } else { "Sync failed" }
                $UpdateArgs.Add("mark-failed")
                $UpdateArgs.Add("--error")
                $UpdateArgs.Add($ErrMsg)
                $UpdateArgs.Add("--")
                $UpdateArgs.Add($Creator)
            }
            $null = & $Script:DLPythonPath @UpdateArgs
        }

        if ($JitterSeconds -gt 0 -and ($i + 1) -lt $Entries.Count -and -not $DryRun) {
            $MinJitter = [double]($JitterSeconds * 0.5)
            $MaxJitter = [double]($JitterSeconds * 1.5)
            $ActualJitter = if ($MaxJitter -gt $MinJitter) {
                [math]::Round((Get-Random -Minimum $MinJitter -Maximum $MaxJitter), 2)
            } else { $JitterSeconds }
            if ($ActualJitter -gt 0) {
                Start-Sleep -Seconds $ActualJitter
            }
        }
    }

    if ($PassThru) {
        return $Results
    }
}
