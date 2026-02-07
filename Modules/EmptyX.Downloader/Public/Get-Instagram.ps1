function Get-Instagram {
    <#
    .SYNOPSIS
        Downloads Instagram content using the Python Core.
    .PARAMETER Target
        Instagram profile URL or username.
    .PARAMETER Output
        Output directory.
    .PARAMETER SmartUpdate
        Only download recent posts (limit 20).
    #>
    [CmdletBinding()]
    [Alias("ig")]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [string]$Target,

        [string]$Output,

        [switch]$SmartUpdate
    )

    $PyArgs = @("main.py", "instagram", $Target)
    if ($Output) { $PyArgs += "--output"; $PyArgs += $Output }
    if ($SmartUpdate) { $PyArgs += "--smart-update" }

    # Execute via Python Core
    Invoke-DLPython -ArgumentList $PyArgs
}
