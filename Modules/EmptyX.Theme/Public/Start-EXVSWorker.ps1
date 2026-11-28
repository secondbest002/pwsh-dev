function Start-EXVSWorker {
    <#
    .SYNOPSIS
    Starts a persistent background EXVS Python NDJSON worker for low-latency rendering.

    .DESCRIPTION
    Keeps one warm Python EXVS process alive so repeated Invoke-EXVS calls skip
    Python interpreter cold-start overhead. Automatically cleans up on PowerShell exit.

    .EXAMPLE
    Start-EXVSWorker
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($Script:EXVSWorker -and -not $Script:EXVSWorker.HasExited) {
        Write-Verbose "EXVS worker is already running (PID: $($Script:EXVSWorker.Id))."
        return $Script:EXVSWorker
    }

    if ($null -eq $Script:EXVSPythonAvailable) {
        $Script:EXVSPythonAvailable = [bool](Get-Command python -ErrorAction SilentlyContinue)
    }
    if (-not $Script:EXVSPythonAvailable) {
        Write-Warning "Python not found. Cannot start EXVS worker."
        return $null
    }

    if ($PSCmdlet.ShouldProcess("EXVS.py --worker", "Start persistent EXVS NDJSON worker")) {
        $Psi = [System.Diagnostics.ProcessStartInfo]::new()
        $Psi.FileName = (Get-Command python -ErrorAction Stop).Source
        $Psi.Arguments = "`"$Script:RichRenderPath`" --worker"
        $Psi.UseShellExecute = $false
        $Psi.RedirectStandardInput = $true
        $Psi.RedirectStandardOutput = $true
        $Psi.RedirectStandardError = $true
        $Psi.CreateNoWindow = $true
        $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        $Psi.StandardInputEncoding = $Utf8NoBom
        $Psi.StandardOutputEncoding = $Utf8NoBom
        $Psi.StandardErrorEncoding = $Utf8NoBom
        $Psi.Environment["PYTHONUTF8"] = "1"
        $Psi.Environment["PYTHONIOENCODING"] = "utf-8"

        $Proc = [System.Diagnostics.Process]::Start($Psi)
        $Proc.BeginErrorReadLine()
        $Script:EXVSWorker = $Proc
        $Script:EXVSWorkerSeq = 0

        if (-not $Script:EXVSExitRegistered) {
            $null = Register-EngineEvent -SourceIdentifier PowerShell.Exiting -Action {
                if (Get-Command Stop-EXVSWorker -ErrorAction SilentlyContinue) {
                    Stop-EXVSWorker -ErrorAction SilentlyContinue
                }
            }
            $Script:EXVSExitRegistered = $true
        }

        Write-Verbose "EXVS worker started (PID: $($Proc.Id))."
        return $Proc
    }
}
