# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  SafeInvoke.ps1 :: Resilient Execution Primitive                             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Invoke-EXSafe {
    <#
    .SYNOPSIS
    Execute a script block with retry logic, timeout, and error handling.
    .DESCRIPTION
    A circuit-breaker style wrapper that provides:
    - Configurable retry attempts
    - Exponential backoff between retries
    - Timeout protection
    - Structured error capture
    - Automatic logging of attempts
    .PARAMETER Action
    The script block to execute.
    .PARAMETER MaxRetries
    Maximum number of retry attempts. Default: 3.
    .PARAMETER DelayMs
    Initial delay between retries in milliseconds. Default: 500.
    .PARAMETER ExponentialBackoff
    If set, doubles the delay after each failed attempt.
    .PARAMETER TimeoutSeconds
    Maximum execution time. Default: 30 seconds.
    .PARAMETER Context
    A label for logging purposes (e.g., function name or operation).
    .PARAMETER SuppressError
    If set, returns $null on failure instead of throwing.
    .PARAMETER Variables
    Optional hashtable of variables to inject into the isolated runspace via SessionStateProxy.SetVariable.
    .PARAMETER ArgumentList
    Optional array of positional arguments passed to Action via AddArgument.
    .PARAMETER PassThruError
    If set, returns a structured error object instead of throwing or returning $null when retries exhaust.
    .EXAMPLE
    Invoke-EXSafe -Action { Invoke-RestMethod $apiUrl } -MaxRetries 5 -Context "API Call"
    .EXAMPLE
    $result = Invoke-EXSafe -Action { Get-Content "C:\data.txt" } -SuppressError
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [scriptblock]$Action,

        [Parameter()]
        [ValidateRange(1, 10)]
        [int]$MaxRetries = 3,

        [Parameter()]
        [ValidateRange(100, 10000)]
        [int]$DelayMs = 500,

        [Parameter()]
        [switch]$ExponentialBackoff,

        [Parameter()]
        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 30,

        [Parameter()]
        [string]$Context = "SafeInvoke",

        [Parameter()]
        [switch]$SuppressError,

        [Parameter()]
        [hashtable]$Variables,

        [Parameter()]
        [object[]]$ArgumentList,

        [Parameter()]
        [switch]$PassThruError
    )

    $CurrentDelay = $DelayMs
    $LastError = $null
    $AttemptCount = 0

    for ($Attempt = 1; $Attempt -le $MaxRetries; $Attempt++) {
        $AttemptCount = $Attempt
        Write-EXLog -Message "Attempt $Attempt/$MaxRetries" -Level Debug -Source $Context

        try {
            # Execute in an isolated runspace configured with current PWD and Stop error preference
            $Runspace = [runspacefactory]::CreateRunspace()
            $Runspace.Open()
            $Ps = [powershell]::Create()
            $Ps.Runspace = $Runspace
            try {
                if ($Variables) {
                    foreach ($VarKey in $Variables.Keys) {
                        $Runspace.SessionStateProxy.SetVariable($VarKey, $Variables[$VarKey])
                    }
                }
                $null = $Ps.AddScript('param($wd) Set-Location -LiteralPath $wd; $ErrorActionPreference = "Stop"').AddArgument($PWD.Path)
                $null = $Ps.AddStatement().AddScript($Action.ToString())
                if ($ArgumentList) {
                    foreach ($Arg in $ArgumentList) {
                        $null = $Ps.AddArgument($Arg)
                    }
                }
                $Async = $Ps.BeginInvoke()

                if (-not $Async.AsyncWaitHandle.WaitOne($TimeoutSeconds * 1000)) {
                    $Ps.Stop()
                    throw [System.TimeoutException]::new("Operation timed out after $TimeoutSeconds seconds")
                }

                try {
                    $Result = $Ps.EndInvoke($Async)
                }
                catch [System.Management.Automation.MethodInvocationException] {
                    if ($_.Exception.InnerException) {
                        throw $_.Exception.InnerException
                    }
                    throw
                }

                if ($Ps.HadErrors -and $Ps.Streams.Error.Count -gt 0) {
                    $firstErr = $Ps.Streams.Error[0]
                    if ($firstErr.Exception) {
                        throw $firstErr.Exception
                    }
                    throw [System.Exception]::new([string]$firstErr)
                }
            }
            finally {
                $Ps.Dispose()
                $Runspace.Dispose()
            }

            if ($Attempt -gt 1) {
                Write-EXLog -Message "Succeeded on attempt $Attempt" -Level Info -Source $Context
            }

            return $Result
        }
        catch {
            $LastError = $_
            Write-EXLog -Message "Attempt $Attempt failed: $($_.Exception.Message)" -Level Warn -Source $Context

            if ($Attempt -lt $MaxRetries) {
                Write-EXLog -Message "Retrying in $($CurrentDelay)ms..." -Level Debug -Source $Context
                Start-Sleep -Milliseconds $CurrentDelay

                if ($ExponentialBackoff) {
                    $CurrentDelay = $CurrentDelay * 2
                }
            }
        }
    }

    # All retries exhausted
    $FinalError = New-EXError -Code "EX_RETRY_EXHAUSTED" `
        -Message "Action failed after $MaxRetries attempts. Last error: $($LastError.Exception.Message)" `
        -Source $Context `
        -InnerException $LastError.Exception

    if ($PassThruError) {
        return [PSCustomObject]@{
            Success  = $false
            Result   = $null
            Error    = $FinalError
            Attempts = $AttemptCount
        }
    }

    if ($SuppressError) {
        return $null
    }

    throw $FinalError
}

function Invoke-EXCommand {
    <#
    .SYNOPSIS
    Safely execute an external command with output capture.
    .DESCRIPTION
    Wrapper for running external executables with proper output/error capture,
    exit code checking, and structured result objects.
    .PARAMETER Command
    The command to execute.
    .PARAMETER Arguments
    Arguments to pass to the command.
    .PARAMETER WorkingDirectory
    Optional working directory for execution.
    .PARAMETER TimeoutSeconds
    Execution timeout. Default: 60 seconds.
    .EXAMPLE
    $result = Invoke-EXCommand -Command "git" -Arguments @("status")
    if ($result.ExitCode -eq 0) { Write-Host $result.Output }
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Command,

        [Parameter(Position = 1)]
        [string[]]$Arguments = @(),

        [Parameter()]
        [string]$WorkingDirectory,

        [Parameter()]
        [int]$TimeoutSeconds = 60
    )

    # Validate command exists
    $CommandPath = Get-Command $Command -ErrorAction SilentlyContinue
    if (-not $CommandPath) {
        return [PSCustomObject]@{
            Success  = $false
            ExitCode = -1
            Output   = ""
            Error    = "Command not found: $Command"
            Duration = [TimeSpan]::Zero
        }
    }

    $StartInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $StartInfo.FileName = $CommandPath.Source
    foreach ($arg in $Arguments) {
        $null = $StartInfo.ArgumentList.Add([string]$arg)
    }
    $StartInfo.UseShellExecute = $false
    $StartInfo.RedirectStandardOutput = $true
    $StartInfo.RedirectStandardError = $true
    $StartInfo.CreateNoWindow = $true

    if ($WorkingDirectory) {
        $StartInfo.WorkingDirectory = $WorkingDirectory
    }

    $Process = [System.Diagnostics.Process]::new()
    $Process.StartInfo = $StartInfo

    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        $Process.Start() | Out-Null

        $StdOut = $Process.StandardOutput.ReadToEndAsync()
        $StdErr = $Process.StandardError.ReadToEndAsync()

        $Exited = $Process.WaitForExit($TimeoutSeconds * 1000)

        if (-not $Exited) {
            $Process.Kill()
            return [PSCustomObject]@{
                Success  = $false
                ExitCode = -1
                Output   = ""
                Error    = "Command timed out after $TimeoutSeconds seconds"
                Duration = $Stopwatch.Elapsed
            }
        }

        $Stopwatch.Stop()

        return [PSCustomObject]@{
            Success  = ($Process.ExitCode -eq 0)
            ExitCode = $Process.ExitCode
            Output   = $StdOut.Result
            Error    = $StdErr.Result
            Duration = $Stopwatch.Elapsed
        }
    }
    catch {
        $Stopwatch.Stop()
        return [PSCustomObject]@{
            Success  = $false
            ExitCode = -1
            Output   = ""
            Error    = $_.Exception.Message
            Duration = $Stopwatch.Elapsed
        }
    }
    finally {
        $Process.Dispose()
    }
}
