function Stop-EXVSWorker {
    <#
    .SYNOPSIS
    Gracefully stops the persistent EXVS Python NDJSON worker.

    .EXAMPLE
    Stop-EXVSWorker
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if (-not $Script:EXVSWorker) {
        return
    }

    if ($PSCmdlet.ShouldProcess("EXVS worker (PID $($Script:EXVSWorker.Id))", "Stop EXVS worker")) {
        try {
            if (-not $Script:EXVSWorker.HasExited) {
                try {
                    $Script:EXVSWorker.StandardInput.WriteLine('{"cmd":"shutdown"}')
                    $Script:EXVSWorker.StandardInput.Flush()
                    $Script:EXVSWorker.StandardInput.Close()
                }
                catch {
                    Write-Verbose "Worker stdin close skipped: $_"
                }

                if (-not $Script:EXVSWorker.WaitForExit(500)) {
                    $Script:EXVSWorker.Kill()
                }
            }
        }
        finally {
            try { $Script:EXVSWorker.Dispose() } catch { Write-Verbose "Worker dispose skipped: $_" }
            $Script:EXVSWorker = $null
            $Script:EXVSWorkerSeq = 0
        }
    }
}
