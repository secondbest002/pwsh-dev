function Invoke-SereneTask {
    <#
    .SYNOPSIS
    Runs a PowerShell scriptblock with a live native TrueColor spinner and elapsed timer.

    .DESCRIPTION
    Executes a scriptblock inside a lightweight .NET PowerShell runspace while rendering
    a smooth ANSI spinner on the main thread (zero Python startup overhead). Propagates
    errors cleanly and returns task output when -PassThru is specified. Note: because the
    scriptblock runs in an isolated runspace, caller-scope local variables and closures
    are not captured automatically.

    .PARAMETER Message
    Task status message shown while running.

    .PARAMETER Action
    Scriptblock to execute.

    .PARAMETER SuccessMessage
    Optional completion message (defaults to Message).

    .PARAMETER ErrorMessage
    Optional failure message (defaults to Message).

    .PARAMETER Spinner
    Spinner frame preset: dots, line, arrow, arc, pulse.

    .PARAMETER ArgumentList
    Optional positional arguments forwarded to the Action scriptblock.

    .PARAMETER Variables
    Optional hashtable of variables injected into the isolated runspace session state.

    .PARAMETER PassThru
    Return the output emitted by the scriptblock.

    .EXAMPLE
    $data = Invoke-SereneTask -Message "Loading config" -Action { Start-Sleep -Milliseconds 300; 42 } -PassThru
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Task runner renders interactive terminal spinner.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,

        [Parameter(Mandatory = $true, Position = 1)]
        [scriptblock]$Action,

        [Parameter()]
        [string]$SuccessMessage,

        [Parameter()]
        [string]$ErrorMessage,

        [Parameter()]
        [ValidateSet("dots", "line", "arrow", "arc", "pulse")]
        [string]$Spinner = "dots",

        [Parameter()]
        [object[]]$ArgumentList,

        [Parameter()]
        [hashtable]$Variables,

        [Parameter()]
        [switch]$PassThru
    )

    $FramesMap = @{
        dots  = @("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")
        line  = @("-", "\", "|", "/")
        arrow = @("←", "↖", "↑", "↗", "→", "↘", "↓", "↙")
        arc   = @("◜", "◠", "◝", "◞", "◡", "◟")
        pulse = @("●", "◉", "○", "◉")
    }

    $Palette = Get-SerenePalette
    $NoColor = -not [string]::IsNullOrEmpty($env:NO_COLOR)
    $IsRedirected = [Console]::IsOutputRedirected
    $AccentAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.accent }
    $SuccessAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.success }
    $ErrorAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.error }
    $MutedAnsi = if ($NoColor) { "" } else { ConvertFrom-HexToAnsiFg -Hex $Palette.muted }
    $Reset = if ($NoColor) { "" } elseif ($PSStyle) { $PSStyle.Reset } else { "$([char]27)[0m" }

    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $Runspace = [runspacefactory]::CreateRunspace()
    $Runspace.Open()
    $Ps = [PowerShell]::Create()
    $Ps.Runspace = $Runspace
    $AsyncResult = $null

    try {
        if ($Variables) {
            foreach ($entry in $Variables.GetEnumerator()) {
                $Runspace.SessionStateProxy.SetVariable([string]$entry.Key, $entry.Value)
            }
        }
        $null = $Ps.AddScript('param($wd) Set-Location -LiteralPath $wd').AddArgument($PWD.Path).AddStatement()
        $null = $Ps.AddScript($Action.ToString())
        if ($ArgumentList) {
            foreach ($arg in $ArgumentList) {
                $null = $Ps.AddArgument($arg)
            }
        }
        $AsyncResult = $Ps.BeginInvoke()

        $Frames = if ($NoColor -or $IsRedirected) { $FramesMap["line"] } else { $FramesMap[$Spinner] }
        $Idx = 0

        if ($NoColor -or $IsRedirected) {
            Write-Host "   ... $Message"
            $null = $AsyncResult.AsyncWaitHandle.WaitOne()
        }
        else {
            while (-not $AsyncResult.IsCompleted) {
                $Frame = $Frames[$Idx % $Frames.Count]
                $Elapsed = "{0:0.0}s" -f $Stopwatch.Elapsed.TotalSeconds
                Write-Host -NoNewline "`r   ${AccentAnsi}${Frame}${Reset}  ${Message} ${MutedAnsi}(${Elapsed})${Reset}   "
                Start-Sleep -Milliseconds 100
                $Idx++
            }
        }

        $Output = $Ps.EndInvoke($AsyncResult)
        $Stopwatch.Stop()
        $ElapsedStr = "{0:0.0}s" -f $Stopwatch.Elapsed.TotalSeconds

        if ($Ps.HadErrors -and $Ps.Streams.Error.Count -gt 0) {
            $ErrRecord = $Ps.Streams.Error[0]
            $FailText = if ($ErrorMessage) { $ErrorMessage } else { $Message }
            $ErrGlyph = if ($NoColor -or $IsRedirected) { "[X]" } else { (Get-EXGlyph "Error") }
            $Prefix = if ($NoColor -or $IsRedirected) { "" } else { "`r" }
            Write-Host "${Prefix}   ${ErrorAnsi}${ErrGlyph}  ${FailText}${Reset} ${MutedAnsi}(${ElapsedStr})${Reset}   "
            throw $ErrRecord
        }

        $OkText = if ($SuccessMessage) { $SuccessMessage } else { $Message }
        $OkGlyph = if ($NoColor -or $IsRedirected) { "[OK]" } else { (Get-EXGlyph "Success") }
        $Prefix = if ($NoColor -or $IsRedirected) { "" } else { "`r" }
        Write-Host "${Prefix}   ${SuccessAnsi}${OkGlyph}  ${OkText}${Reset} ${MutedAnsi}(${ElapsedStr})${Reset}   "

        if ($PassThru) {
            return $Output
        }
    }
    catch {
        if ($Stopwatch.IsRunning) {
            $Stopwatch.Stop()
            $ElapsedStr = "{0:0.0}s" -f $Stopwatch.Elapsed.TotalSeconds
            $FailText = if ($ErrorMessage) { $ErrorMessage } else { $Message }
            $ErrGlyph = if ($NoColor -or $IsRedirected) { "[X]" } else { (Get-EXGlyph "Error") }
            $Prefix = if ($NoColor -or $IsRedirected) { "" } else { "`r" }
            Write-Host "${Prefix}   ${ErrorAnsi}${ErrGlyph}  ${FailText}${Reset} ${MutedAnsi}(${ElapsedStr})${Reset}   "
        }
        throw
    }
    finally {
        $Ps.Dispose()
        $Runspace.Dispose()
    }
}
