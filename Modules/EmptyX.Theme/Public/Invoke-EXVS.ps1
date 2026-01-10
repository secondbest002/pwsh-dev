function Invoke-EXVS {
    [CmdletBinding()]
    param(
        [string]$Mode = "smart",
        [object]$Payload
    )
    
    # Optimization: Cache python availability check
    if ($null -eq $Script:EXVSPythonAvailable) {
        $Script:EXVSPythonAvailable = [bool](Get-Command python -ErrorAction SilentlyContinue)
    }

    if (-not $Script:EXVSPythonAvailable) {
        Write-Warning "Python not found. EXVS rendering disabled."
        return
    }
    
    $Envelope = @{
        theme = Get-SerenePalette
        data  = $Payload
    }

    try {
        $Json = $Envelope | ConvertTo-Json -Depth 10 -Compress
        $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Json)
        $B64 = [Convert]::ToBase64String($Bytes)
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        & python "$RichRenderPath" $Mode $B64
    }
    catch {
        Write-Error "EXVS Rendering Failed: $_"
    }
}
