# ==============================================================================
#  Invoke-DLBatch.ps1 :: Multi-Platform Batch Dispatcher (Alias: dl)
# ==============================================================================

function Test-DLTargetSafe {
    <#
    .SYNOPSIS
        Validates that a dispatch target does not contain CLI option prefixes or control characters.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()]
        [string]$Target
    )

    if ([string]::IsNullOrWhiteSpace($Target)) {
        return $false
    }

    $Trimmed = $Target.Trim()
    if ($Trimmed.StartsWith("-")) {
        return $false
    }

    if ($Trimmed -match '[\x00-\x1F\x7F]') {
        return $false
    }

    return $true
}

function Invoke-DLBatch {
    <#
    .SYNOPSIS
        Dispatches one or more URLs or a batch file across registered downloader engines.
    .DESCRIPTION
        Validates targets, resolves matching engines (Instagram, MissAV, LeakGallery),
        applies unified presets and cross-platform dry-run flags, and aggregates structured results.
    .PARAMETER Target
        One or more URLs to dispatch. Accepts pipeline input.
    .PARAMETER BatchFile
        Path to a UTF-8 text file containing one URL per line (# comments and blank lines ignored).
    .PARAMETER Preset
        Optional preset name from Data/presets.json or user presets.json.
    .PARAMETER Output
        Optional output directory override passed to target engines.
    .PARAMETER DryRun
        Runs in non-destructive preview mode (DryRun for Instagram, Info for MissAV/LeakGallery).
    .PARAMETER StopOnError
        Halts remaining batch items immediately upon the first invalid or failed item.
    .PARAMETER PassThru
        Returns structured per-item dispatch result objects to the pipeline.
    .EXAMPLE
        dl "https://www.instagram.com/nasa/" -Preset Dry-Audit -PassThru
    .EXAMPLE
        Invoke-DLBatch -BatchFile .\urls.txt -Preset Quick-Sync -PassThru
    #>
    [CmdletBinding(DefaultParameterSetName = 'Direct')]
    [Alias('dl')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Direct')]
        [string[]]$Target,

        [Parameter(Mandatory, ParameterSetName = 'Batch')]
        [ValidateScript({ Test-Path $_ -PathType Leaf })]
        [string]$BatchFile,

        [Parameter(Mandatory, ParameterSetName = 'Clipboard')]
        [Alias('Clip')]
        [switch]$FromClipboard,

        [string]$Preset,

        [string]$Output,

        [string]$ExportFailed,

        [switch]$DryRun,

        [switch]$StopOnError,

        [switch]$PassThru
    )

    begin {
        $RawItems = [System.Collections.Generic.List[string]]::new()
        $Results = [System.Collections.Generic.List[PSCustomObject]]::new()

        if (-not [string]::IsNullOrWhiteSpace($Preset)) {
            if (-not (Get-Command -Name 'Get-DLPresetCatalog' -ErrorAction SilentlyContinue)) {
                . (Join-Path $PSScriptRoot "..\Private\Core\Presets.ps1")
            }
            $Catalog = Get-DLPresetCatalog
            $MatchedPreset = $Catalog.Keys | Where-Object { $_.Equals($Preset, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if (-not $MatchedPreset) {
                $Available = @($Catalog.Keys) -join ", "
                throw "[Dispatcher] Unknown preset '$Preset'. Available presets: $Available"
            }
            $Preset = $MatchedPreset
        }

        if ($PSCmdlet.ParameterSetName -eq 'Batch' -and $BatchFile) {
            foreach ($Line in (Get-Content -LiteralPath $BatchFile -Encoding UTF8)) {
                if ($null -eq $Line) { continue }
                $Trimmed = $Line.Trim()
                if (-not $Trimmed -or $Trimmed.StartsWith('#')) {
                    continue
                }
                $RawItems.Add($Trimmed)
            }
        }
        elseif ($PSCmdlet.ParameterSetName -eq 'Clipboard' -and $FromClipboard) {
            $ClipText = ""
            try {
                $RawClip = Get-Clipboard -Raw -ErrorAction SilentlyContinue
                if ($RawClip) { $ClipText = [string]$RawClip }
            }
            catch {
                Write-Verbose "[Dispatcher] Clipboard read error: $_"
            }

            if ($ClipText) {
                $SeenClip = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $UrlMatches = [regex]::Matches($ClipText, 'https?://[^\s"''<>]+')
                foreach ($m in $UrlMatches) {
                    $Candidate = $m.Value.Trim().TrimEnd('.,;)')
                    if (-not (Test-DLTargetSafe -Target $Candidate)) { continue }
                    if ((Get-DLEngine -Url $Candidate) -and $SeenClip.Add($Candidate)) {
                        $RawItems.Add($Candidate)
                    }
                }
            }
        }
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq 'Direct' -and $Target) {
            foreach ($Entry in $Target) {
                if ($null -eq $Entry) { continue }
                if ($Entry -match '[\r\n]' -or $Entry.Trim().StartsWith('-') -or $Entry -match '[\x00-\x1F\x7F]') {
                    $RawItems.Add($Entry)
                    continue
                }

                $Trimmed = $Entry.Trim()
                if (-not $Trimmed -or $Trimmed.StartsWith('#')) {
                    continue
                }
                $RawItems.Add($Trimmed)
            }
        }
    }

    end {
        $BatchStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        if (-not $DryRun -and (Get-Command -Name 'Assert-DLDiskSpace' -ErrorAction SilentlyContinue)) {
            $CheckDir = if (-not [string]::IsNullOrWhiteSpace($Output)) { $Output } else { Get-DLConfig -Key "DefaultPath" }
            if ($CheckDir) { Assert-DLDiskSpace -Path $CheckDir }
        }
        foreach ($Item in $RawItems) {
            $Sw = [System.Diagnostics.Stopwatch]::StartNew()

            if (-not (Test-DLTargetSafe -Target $Item)) {
                $Sw.Stop()
                Write-Warning "[Dispatcher] Rejected unsafe target: '$Item'"
                $Results.Add([PSCustomObject]@{
                        Target         = $Item
                        Engine         = $null
                        Preset         = if ($Preset) { $Preset } else { $null }
                        Success        = $false
                        ExitCode       = 1
                        ErrorCategory  = "INVALID_TARGET"
                        ElapsedSeconds = [math]::Round($Sw.Elapsed.TotalSeconds, 2)
                        RawResult      = $null
                    })
                if ($StopOnError) { break }
                continue
            }

            $Engine = Get-DLEngine -Url $Item
            if (-not $Engine) {
                $Sw.Stop()
                Write-Warning "[Dispatcher] No registered engine supports URL: '$Item'"
                $Results.Add([PSCustomObject]@{
                        Target         = $Item
                        Engine         = $null
                        Preset         = if ($Preset) { $Preset } else { $null }
                        Success        = $false
                        ExitCode       = 1
                        ErrorCategory  = "UNSUPPORTED_ENGINE"
                        ElapsedSeconds = [math]::Round($Sw.Elapsed.TotalSeconds, 2)
                        RawResult      = $null
                    })
                if ($StopOnError) { break }
                continue
            }

            $DispatchOptions = @{
                PassThru = $true
            }
            if (-not [string]::IsNullOrWhiteSpace($Output)) {
                $DispatchOptions['Output'] = $Output
            }
            if ($DryRun) {
                if ($Engine.Name -eq 'Instagram') {
                    $DispatchOptions['DryRun'] = $true
                }
                else {
                    $DispatchOptions['Info'] = $true
                }
            }

            $IsSuccess = $true
            $ExitCode = 0
            $ErrorCategory = $null
            $Raw = $null

            try {
                if (-not [string]::IsNullOrWhiteSpace($Preset)) {
                    $Raw = Invoke-DLEngine -Url $Item -Options $DispatchOptions -Preset $Preset
                }
                else {
                    $Raw = Invoke-DLEngine -Url $Item -Options $DispatchOptions
                }

                if ($null -ne $Raw) {
                    $StatusProp = $Raw.PSObject.Properties['Status']
                    $SuccessProp = $Raw.PSObject.Properties['Success']
                    if (($StatusProp -and $StatusProp.Value -in @('Failed', 'Error', 'Blocked')) -or ($SuccessProp -and $SuccessProp.Value -eq $false)) {
                        $IsSuccess = $false
                        $ExitCode = 1
                        $ErrCatProp = $Raw.PSObject.Properties['ErrorCategory']
                        $ErrorCategory = if ($ErrCatProp -and $ErrCatProp.Value) { [string]$ErrCatProp.Value } else { "ENGINE_FAILURE" }
                    }
                }
            }
            catch {
                $IsSuccess = $false
                $ExitCode = 1
                $ErrorCategory = "ENGINE_EXCEPTION"
                $Raw = $_.Exception.Message
                Write-Warning "[Dispatcher] Engine '$($Engine.Name)' failed for '$Item': $Raw"
            }

            $Sw.Stop()
            $GuidanceObj = if (-not $IsSuccess -and $ErrorCategory -and (Get-Command -Name 'Get-DLErrorGuidance' -ErrorAction SilentlyContinue)) {
                Get-DLErrorGuidance -ErrorCategory $ErrorCategory
            }
            else {
                $null
            }

            if (-not $DryRun) {
                $PartialId = ($Item -replace '[^a-zA-Z0-9._-]', '_')
                if ($PartialId.Length -gt 80) { $PartialId = $PartialId.Substring(0, 80) }
                if ($IsSuccess) {
                    if (Get-Command -Name 'Complete-DLPartial' -ErrorAction SilentlyContinue) {
                        Complete-DLPartial -Platform $Engine.Name -VideoId $PartialId
                    }
                }
                else {
                    if (Get-Command -Name 'Register-DLPartial' -ErrorAction SilentlyContinue) {
                        $DestForPartial = if (-not [string]::IsNullOrWhiteSpace($Output)) { $Output } else { Get-DLConfig -Key "DefaultPath" }
                        if (-not $DestForPartial) { $DestForPartial = "." }
                        Register-DLPartial -Url $Item -Platform $Engine.Name -VideoId $PartialId -OutputPath $DestForPartial -Options @{
                            Preset        = $Preset
                            ErrorCategory = $ErrorCategory
                        }
                    }
                }
            }

            $Results.Add([PSCustomObject]@{
                    Target         = $Item
                    Engine         = $Engine.Name
                    Preset         = if ($Preset) { $Preset } else { $null }
                    Success        = $IsSuccess
                    ExitCode       = $ExitCode
                    ErrorCategory  = $ErrorCategory
                    Guidance       = $GuidanceObj
                    ElapsedSeconds = [math]::Round($Sw.Elapsed.TotalSeconds, 2)
                    RawResult      = $Raw
                })

            if (-not $IsSuccess -and $StopOnError) {
                break
            }
        }

        $BatchStopwatch.Stop()
        $SucceededCount = @($Results | Where-Object { $_.Success }).Count
        $FailedCount = $Results.Count - $SucceededCount

        if (-not [string]::IsNullOrWhiteSpace($ExportFailed) -and $FailedCount -gt 0) {
            $FailedTargets = @($Results | Where-Object { -not $_.Success } | ForEach-Object { $_.Target })
            $ExportParent = Split-Path -Path $ExportFailed -Parent
            if ($ExportParent -and -not (Test-Path -LiteralPath $ExportParent)) {
                $null = New-Item -ItemType Directory -Path $ExportParent -Force
            }
            $FailedTargets | Set-Content -LiteralPath $ExportFailed -Encoding UTF8
        }
        $TotalDownloaded = 0
        $TotalSkipped = 0
        foreach ($R in $Results) {
            if ($null -ne $R.RawResult) {
                $DlProp = $R.RawResult.PSObject.Properties['Downloaded']
                $SkProp = $R.RawResult.PSObject.Properties['Skipped']
                if ($DlProp -and $null -ne $DlProp.Value) { $TotalDownloaded += [int]$DlProp.Value }
                if ($SkProp -and $null -ne $SkProp.Value) { $TotalSkipped += [int]$SkProp.Value }
            }
        }

        if (Get-Command -Name 'Publish-EXEvent' -ErrorAction SilentlyContinue) {
            Publish-EXEvent -EventName "DLBatchCompleted" -Data @{
                Source     = "DLBatch"
                Downloaded = $TotalDownloaded
                Skipped    = $TotalSkipped
                Failed     = $FailedCount
                DurationMs = [int]$BatchStopwatch.ElapsedMilliseconds
                Total      = $Results.Count
                Succeeded  = $SucceededCount
                Preset     = if ($Preset) { $Preset } else { $null }
                Timestamp  = [datetime]::Now
            }
        }

        if ($PassThru) {
            return $Results.ToArray()
        }

        if (Get-Command -Name 'Write-SereneLog' -ErrorAction SilentlyContinue) {
            Write-SereneLog -Message "Batch complete: $SucceededCount/$($Results.Count) succeeded, $FailedCount failed." -Style $(if ($FailedCount -gt 0) { 'Warning' } else { 'Info' })
        }
    }
}
