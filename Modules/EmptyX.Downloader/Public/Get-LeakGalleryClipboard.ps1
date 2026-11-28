function Get-LeakGalleryClipboard {
    <#
    .SYNOPSIS
        Downloads LeakGallery URLs from the Windows clipboard (one-shot or watch mode).
    .DESCRIPTION
        Reads the clipboard, extracts valid leakgallery.com URLs, validates them for
        safety, and dispatches them to Get-LeakGallery. Supports -Watch polling mode.
    .EXAMPLE
        lg-clip
    .EXAMPLE
        lg-clip -Watch -Type Videos -SplitByType
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [CmdletBinding()]
    [Alias("lg-clip")]
    param(
        [switch]$Watch,

        [ValidateRange(0, 10000)]
        [int]$MaxPolls = 0,

        [string]$Output,

        [ValidateSet("All", "Photos", "Videos")]
        [string]$Type = "All",

        [ValidateSet("MostRecent", "MostViewed", "MostLiked")]
        [string]$Sort = "MostRecent",

        [ValidateRange(1, 100)]
        [int]$MaxPages = 5,

        [ValidateRange(1, 32)]
        [int]$Threads = 4,

        [switch]$SplitByType,
        [switch]$Open,
        [switch]$Metadata,
        [switch]$Info,
        [switch]$Force,
        [switch]$PassThru
    )

    $Seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $Results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $UrlRegex = [regex]'https?://(?:www\.)?leakgallery\.com/[^\s"''<>]+'

    $PollCount = 0
    do {
        $PollCount++
        $ClipText = ""
        try {
            $RawClip = Get-Clipboard -Raw -ErrorAction SilentlyContinue
            if ($RawClip) { $ClipText = [string]$RawClip }
        }
        catch {
            Write-Verbose "[LeakGallery] Clipboard read error: $_"
        }

        if ($ClipText) {
            $MatchesFound = $UrlRegex.Matches($ClipText)
            foreach ($m in $MatchesFound) {
                $Url = $m.Value.Trim().TrimEnd('.,;)')
                if (-not $Url -or $Url.StartsWith("-") -or ($Url -match '[\x00-\x1f\x7f]')) {
                    continue
                }
                if ((Get-Command -Name 'Test-DLTargetSafe' -ErrorAction SilentlyContinue)) {
                    if (-not (Test-DLTargetSafe -Target $Url)) {
                        continue
                    }
                }
                if ($Seen.Add($Url)) {
                    $CallParams = @{
                        Target      = $Url
                        Type        = $Type
                        Sort        = $Sort
                        MaxPages    = $MaxPages
                        SplitByType = [bool]$SplitByType
                        Open        = [bool]$Open
                        Metadata    = [bool]$Metadata
                        Info        = [bool]$Info
                        Force       = [bool]$Force
                        PassThru    = $true
                    }
                    if ($PSBoundParameters.ContainsKey('Threads')) { $CallParams["Threads"] = $Threads }
                    if ($Output) { $CallParams["Output"] = $Output }
                    $Res = Get-LeakGallery @CallParams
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
