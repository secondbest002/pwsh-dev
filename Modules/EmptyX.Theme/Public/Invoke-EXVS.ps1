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
        # Fast-path: route through warm NDJSON worker when active
        if ($Script:EXVSWorker -and -not $Script:EXVSWorker.HasExited) {
            try {
                $Script:EXVSWorkerSeq = [int]$Script:EXVSWorkerSeq + 1
                $ReqId = $Script:EXVSWorkerSeq
                $WorkerMsg = @{
                    id    = $ReqId
                    mode  = $Mode
                    theme = $Envelope.theme
                    data  = $Envelope.data
                } | ConvertTo-Json -Depth 12 -Compress
                $Script:EXVSWorker.StandardInput.WriteLine($WorkerMsg)
                $Script:EXVSWorker.StandardInput.Flush()

                $Sentinel = "__EXVS_DONE__:$ReqId"
                $WorkerLines = [System.Collections.Generic.List[string]]::new()
                $SawSentinel = $false
                while ($null -ne ($OutLine = $Script:EXVSWorker.StandardOutput.ReadLine())) {
                    if ($OutLine -eq $Sentinel) {
                        $SawSentinel = $true
                        break
                    }
                    $WorkerLines.Add($OutLine)
                }
                if (-not $SawSentinel) {
                    throw [System.IO.EndOfStreamException]::new("EXVS worker closed stdout before emitting completion sentinel for request $ReqId.")
                }
                foreach ($Line in $WorkerLines) {
                    Write-Output $Line
                }
                return
            }
            catch {
                Write-Verbose "EXVS worker pipe failed, falling back to one-shot --stdin: $_"
                try { Stop-EXVSWorker -ErrorAction SilentlyContinue } catch { Write-Verbose "Worker cleanup skipped: $_" }
            }
        }

        $Json = $Envelope | ConvertTo-Json -Depth 12 -Compress
        $PrevOutputEncoding = $OutputEncoding
        $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        try {
            $Json | & python "$Script:RichRenderPath" $Mode --stdin
        }
        finally {
            $OutputEncoding = $PrevOutputEncoding
        }
    }
    catch {
        Write-Error "EXVS Rendering Failed: $_"
    }
}
