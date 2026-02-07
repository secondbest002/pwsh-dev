function Get-TikTok {
    <#
    .SYNOPSIS
        Downloads TikTok videos using the Python Core.
    .PARAMETER Url
        TikTok video URL.
    .PARAMETER Output
        Output directory.
    #>
    [CmdletBinding()]
    [Alias("tk")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Url,

        [string]$Output
    )

    $PyArgs = @("main.py", "tiktok", $Url)
    if ($Output) { $PyArgs += "--output"; $PyArgs += $Output }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}
