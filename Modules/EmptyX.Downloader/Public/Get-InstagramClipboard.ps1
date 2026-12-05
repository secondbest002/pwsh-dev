# ==============================================================================
#  Get-InstagramClipboard.ps1 :: Clipboard Capture for Instagram (Alias: ig-clip)
# ==============================================================================

function Get-InstagramClipboard {
    <#
    .SYNOPSIS
        Downloads Instagram URLs from the Windows clipboard (one-shot or watch mode).
    .DESCRIPTION
        Reads the clipboard, extracts valid instagram.com URLs, validates them for
        safety, deduplicates per session, and dispatches them to Get-Instagram.
    .EXAMPLE
        ig-clip
    .EXAMPLE
        ig-clip -Watch -Preset Quick-Sync
    #>
    [CmdletBinding()]
    [Alias("ig-clip")]
    param(
        [switch]$Watch,

        [ValidateRange(0, 10000)]
        [int]$MaxPolls = 0,

        [string]$Output,

        [string]$Preset,

        [switch]$SmartUpdate,

        [switch]$DryRun,

        [switch]$Force,

        [switch]$PassThru
    )

    $Seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $UrlRegex = [regex]'https?://(?:www\.)?instagram\.com/[^\s"''<>]+'

    $PollCount = 0
    do {
        $PollCount++
        $ClipText = ""
        try {
            $RawClip = Get-Clipboard -Raw -ErrorAction SilentlyContinue
            if ($RawClip) { $ClipText = [string]$RawClip }
        }
        catch {
            Write-Verbose "[Instagram] Clipboard read error: $_"
        }

        if ($ClipText) {
            $MatchesFound = $UrlRegex.Matches($ClipText)
            foreach ($m in $MatchesFound) {
                $Url = $m.Value.Trim().TrimEnd('.,;)')
                if (-not $Url -or $Url.StartsWith("-") -or ($Url -match '[\x00-\x1f\x7f]')) {
                    continue
                }
                if (Get-Command -Name 'Test-DLTargetSafe' -ErrorAction SilentlyContinue) {
                    if (-not (Test-DLTargetSafe -Target $Url)) {
                        continue
                    }
                }
                if ($Seen.Add($Url)) {
                    $CallParams = @{
                        Target   = $Url
                        PassThru = $true
                    }
                    if ($Output) { $CallParams["Output"] = $Output }
                    if ($Preset) { $CallParams["Preset"] = $Preset }
                    if ($SmartUpdate) { $CallParams["SmartUpdate"] = $true }
                    if ($DryRun) { $CallParams["DryRun"] = $true }
                    if ($Force) { $CallParams["Force"] = $true }

                    $Res = Get-Instagram @CallParams
                    foreach ($r in @($Res)) {
                        if ($r) { $Results.Add($r) }
                    }
                }
            }
        }

        if (-not $Watch) { break }
        if ($MaxPolls -gt 0 -and $PollCount -ge $MaxPolls) { break }
        Start-Sleep -Seconds 1
    } while ($Watch)

    if ($PassThru) {
        return $Results
    }
}
