function Write-SereneLive {
    <#
    .SYNOPSIS
    Renders a live-updating display.
    
    .PARAMETER Content
    Hashtable of content to render (any EXVS mode).
    
    .PARAMETER Mode
    EXVS render mode (table, panel, chart, etc.).
    
    .PARAMETER Duration
    How long to display in seconds.
    
    .EXAMPLE
    Write-SereneLive -Content @{title="Stats"; breakdown=@(@{label="CPU";value=45;total=100})} -Mode breakdown -Duration 3
    #>
    [CmdletBinding(DefaultParameterSetName = "Static")]
    param(
        [Parameter(Mandatory, Position = 0, ParameterSetName = "Static")]
        [hashtable]$Content,

        [Parameter(Mandatory, ValueFromPipeline = $true, ParameterSetName = "Stream")]
        [hashtable]$Frame,
        
        [Parameter()]
        [string]$Mode = "auto",
        
        [Parameter(ParameterSetName = "Static")]
        [double]$Duration = 2.0,
        
        [Parameter()]
        [int]$RefreshRate = 4
    )

    begin {
        $ActiveTheme = Get-SerenePalette
        $LiveProc = $null
        if ($PSCmdlet.ParameterSetName -eq "Stream") {
            if ($null -eq $Script:EXVSPythonAvailable) {
                $Script:EXVSPythonAvailable = [bool](Get-Command python -ErrorAction SilentlyContinue)
            }
            if (-not $Script:EXVSPythonAvailable) {
                Write-Warning "Python not found. EXVS live streaming disabled."
            }
            else {
                $Psi = [System.Diagnostics.ProcessStartInfo]::new()
                $Psi.FileName = (Get-Command python -ErrorAction Stop).Source
                $Psi.Arguments = "`"$Script:RichRenderPath`" --live-stream --refresh-rate $RefreshRate"
                $Psi.UseShellExecute = $false
                $Psi.RedirectStandardInput = $true
                $Psi.RedirectStandardOutput = $false
                $Psi.RedirectStandardError = $false
                $Psi.StandardInputEncoding = [System.Text.UTF8Encoding]::new($false)
                $Psi.Environment["PYTHONUTF8"] = "1"
                $Psi.Environment["PYTHONIOENCODING"] = "utf-8"
                $LiveProc = [System.Diagnostics.Process]::Start($Psi)
            }
        }
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq "Stream" -and $LiveProc -and -not $LiveProc.HasExited) {
            $Line = @{
                mode  = $Mode
                theme = $ActiveTheme
                data  = $Frame
            } | ConvertTo-Json -Depth 12 -Compress
            $LiveProc.StandardInput.WriteLine($Line)
            $LiveProc.StandardInput.Flush()
        }
    }

    end {
        if ($PSCmdlet.ParameterSetName -eq "Stream") {
            if ($LiveProc) {
                try {
                    if (-not $LiveProc.HasExited) {
                        try {
                            $LiveProc.StandardInput.WriteLine('{"cmd":"stop"}')
                            $LiveProc.StandardInput.Flush()
                            $LiveProc.StandardInput.Close()
                        }
                        catch {
                            Write-Verbose "Live stream stdin close skipped: $_"
                        }
                        if (-not $LiveProc.WaitForExit(3000)) {
                            $LiveProc.Kill()
                        }
                    }
                }
                finally {
                    $LiveProc.Dispose()
                }
            }
            return
        }

        $Payload = @{
            content      = $Content
            mode         = $Mode
            duration     = $Duration
            refresh_rate = $RefreshRate
        }
        
        Invoke-EXVS -Mode live -Payload $Payload
    }
}
