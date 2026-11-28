function Show-RichHelp {
    <#
    .SYNOPSIS
        Displays PowerShell help topics using the Rich Python library for extended formatting.

    .DESCRIPTION
        The Show-RichHelp cmdlet displays help for PowerShell cmdlets, functions, and scripts
        using a Python-based renderer that provides syntax highlighting, panels, and tables.
        
        It acts as a wrapper around Get-Help, capturing the help object, serializing it to JSON,
        and passing it to the 'rich_help.py' script.

    .PARAMETER Name
        The name of the cmdlet, function, script, or topic to display help for.

    .PARAMETER Full
        Displays the entire help article.

    .PARAMETER Examples
        Displays only the examples.

    .PARAMETER Detailed
        Displays detailed information, including parameters and examples.

    .PARAMETER Parameters
        Displays only the parameters.

    .EXAMPLE
        Show-RichHelp Get-ChildItem
        Displays the default help view for Get-ChildItem.

    .EXAMPLE
        Show-RichHelp Get-ChildItem -Examples
        Displays only the examples for Get-ChildItem.
    #>
    [CmdletBinding(DefaultParameterSetName = 'All')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [string]$Name,

        [Parameter(ParameterSetName = 'All')]
        [switch]$Full,

        [Parameter(ParameterSetName = 'All')]
        [switch]$Detailed,

        [Parameter(ParameterSetName = 'Examples')]
        [switch]$Examples,

        [Parameter(ParameterSetName = 'Parameters')]
        [switch]$Parameters


    )

    process {
        # Define paths
        $ScriptPath = Join-Path (Split-Path (Get-Module EmptyX.Core).Path) "scripts\rich_help.py"
        
        if (-not (Test-Path $ScriptPath)) {
            Write-Error "Rich Help script not found at: $ScriptPath"
            return
        }

        # Resolve Python Executable with robust fallback chain
        # Priority: Direct Scoop paths first (bypass shims) → PATH fallback
        $PythonExe = $null
        
        # Try direct Scoop paths first to avoid shim stderr noise
        $ScoopPaths = @(
            (Join-Path $HOME 'scoop\apps\python\current\python.exe'),           # User scope
            (Join-Path $env:ProgramData 'scoop\apps\python\current\python.exe') # Global scope
        )
        
        foreach ($Path in $ScoopPaths) {
            if (Test-Path $Path) {
                $PythonExe = $Path
                break
            }
        }
        
        # Fallback to PATH (which may include shims)
        if (-not $PythonExe) {
            foreach ($Candidate in @('python', 'python3')) {
                $Cmd = Get-Command $Candidate -ErrorAction SilentlyContinue
                if ($Cmd) {
                    $PythonExe = $Cmd.Source
                    break
                }
            }
        }
        if (-not $PythonExe) {
            Write-Error "Python not found. Install Python via 'scoop install python' or add it to PATH."
            return
        }

        # Construct Get-Help arguments
        # Strategy: Always get Full help so Python has all data to render,
        # UNLESS -Examples or -Parameters is specified (they conflict with -Full in Get-Help).
        # Python handles view filtering via --examples-only / --parameters-only flags.
        $HelpArgs = @{ Name = $Name }
        if ($Examples -or $Parameters) {
            # Don't set Full — it conflicts with these parameter sets in Get-Help.
            # We still get enough data for Python to render the targeted view.
            if ($Examples) { $HelpArgs['Examples'] = $true }
            if ($Parameters) { $HelpArgs['Parameter'] = '*' }
        }
        else {
            # Default: get Full help object so we have all sections
            $HelpArgs['Full'] = $true
        }
        
        Write-Progress -Activity "Rich Help" -Status "Retrieving Help for $Name..."
        $HelpObj = Get-Help @HelpArgs -ErrorAction Stop

        if (-not $HelpObj) {
            Write-Warning "No help found for $Name"
            return
        }

        # Serialize Data
        # We perform specific selection to match the Python script's expected schema
        $Payload = $HelpObj | Select-Object `
            Name, 
        Synopsis, 
        @{N = 'SyntaxStr'; E = { ($_.syntax | Out-String).Trim() } }, 
        @{N = 'DescriptionText'; E = { ($_.description | Out-String).Trim() } }, 
        @{N = 'ParametersList'; E = { $_.parameters.parameter | ForEach-Object { 
                    @{ 
                        name         = $_.name; 
                        type         = $_.type.name; 
                        required     = $_.required; 
                        description  = ($_.description | Out-String).Trim(); 
                        position     = $_.position; 
                        defaultValue = $_.defaultValue; 
                        aliases      = $_.aliases 
                    } 
                } }
        }, 
        @{N = 'ExamplesList'; E = { $_.examples.example | ForEach-Object { 
                    @{ 
                        title        = ($_.title | Out-String).Trim(); 
                        code         = ($_.code | Out-String).Trim(); 
                        remarks      = ($_.remarks | Out-String).Trim(); 
                        introduction = ($_.introduction | Out-String).Trim() 
                    } 
                } }
        }, 
        @{N = 'RelatedLinksText'; E = { ($_.relatedLinks | Out-String).Trim() } }

        # Create Temp File
        $TempFile = [System.IO.Path]::GetTempFileName()
        try {
            $Payload | ConvertTo-Json -Depth 6 | Set-Content -Path $TempFile -Encoding UTF8

            # Build Python Command
            $PyArgs = @($ScriptPath, "--file", $TempFile)
            if ($Examples) { $PyArgs += "--examples-only" }
            if ($Parameters) { $PyArgs += "--parameters-only" }


            # Clear progress bar BEFORE Python renders to prevent UI overlap
            Write-Progress -Activity "Rich Help" -Completed

            # Invoke Python and fall back to native Get-Help on failure
            & $PythonExe $PyArgs
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Rich Help renderer exited with code $LASTEXITCODE. Falling back to native Get-Help."
                Get-Help @HelpArgs
            }
        }
        finally {
            # Safety net: ensure progress is cleared even on error
            Write-Progress -Activity "Rich Help" -Completed -ErrorAction SilentlyContinue
            if (Test-Path $TempFile) {
                Remove-Item $TempFile -ErrorAction SilentlyContinue
            }
        }
    }
}
