function Show-EmptyXConfig {
    <#
    .SYNOPSIS
        Launches the Interactive Config TUI (Python-powered).
    .DESCRIPTION
        Provides a split-pane dashboard to manage EmptyX modules and secrets.
        Uses a Python backend for rendering the UI.
    .EXAMPLE
        config-ui
    #>
    [CmdletBinding()]
    [Alias("config-ui")]
    param()

    process {
        Write-Host "Loading Config TUI..." -ForegroundColor Cyan

        # 1. Gather Data
        $ConfigStore = Get-ConfigStore
        $SecretStore = Get-SecretStore
        
        # 2. Transform into Hybrid Structure
        # Structure: { Modules: { Name: { Config: {}, Secrets: {} } } }
        $Payload = @{ Modules = @{} }
        
        # Helper to merge
        function Merge-Store {
            param($Store, $Type)
            if ($null -eq $Store) { return }
            foreach ($ModName in $Store.Keys) {
                if (-not $Payload.Modules.ContainsKey($ModName)) {
                    $Payload.Modules[$ModName] = @{ Config = @{}; Secrets = @{} }
                }
                $Payload.Modules[$ModName][$Type] = $Store[$ModName]
            }
        }
        
        Merge-Store -Store $ConfigStore -Type "Config"
        Merge-Store -Store $SecretStore -Type "Secrets"
        
        $JsonInput = $Payload | ConvertTo-Json -Depth 10 -Compress
        
        # 3. Invoke Python Script
        $ScriptPath = Join-Path $PSScriptRoot "..\Private\ConfigTUI.py"
        $ScriptPath = Resolve-Path $ScriptPath
        
        # We use a temporary file to pass data if stdin is flaky, but pipe is better
        # PowerShell 7 pipe to python works well.
        
        # Use simple python command. 
        # We need to capture Output to process the result.
        # We must output directly to Host for the TUI to show up, 
        # BUT we also need to capture the final JSON.
        # Problem: If we capture output, the TUI won't show in real-time.
        # Solution: The Python script writes the TUI to stderr or directs to console, 
        # but prints the final JSON to stdout at the very end.
        # Rich Console(force_terminal=True) usually writes to stdout.
        # 
        # Better approach: Python script writes TUI to standard output, and we rely on 
        # the user closing the app to get the final chunk.
        # In PowerShell `App = ...` captures ALL output. The user won't see the TUI.
        #
        # FIX: We launch Python ensuring it creates a UI.
        # If we use `Start-Process`, we can't capture output easily without files.
        #
        # Let's use a Temp File for the Output JSON to ensure separation.
        
        $TempOut = [System.IO.Path]::GetTempFileName()
        
        try {
            # Pass input via Pipe, but how to handle TUI output?
            # If we run `Get-Content ... | python ...`, python's stdout is piped. TUI breaks.
            #
            # The standard way to run a TUI from a script wrapper is to NOT pipe stdout.
            # But we need data back.
            #
            # Strategy:
            # 1. Write Input JSON to TempFile A.
            # 2. Launch Python with `input_file` and `output_file` args (or hardcoded logic).
            # 3. Python reads A, runs TUI (drawing to Console directly), writes Result to B.
            
            $TempIn = [System.IO.Path]::GetTempFileName()
            $JsonInput | Set-Content $TempIn -Encoding UTF8
            
            # Python is invoked AFTER this try block using pipe-based input
            # (see `cat $TempIn | python` below) to avoid shell redirection issues.
        }
        catch {
            Write-Error "Failed to prepare TUI: $_"
            return
        }
        
        # We need to Modify ConfigTUI.py slightly to handle file-based I/O for the result
        # because capturing mixed TUI/Data stdout is messy.
        
        # Environment Variable approach
        $Env:EXVS_CONFIG_OUTPUT = $TempOut
        
        # Invoke via Start-Process to ensure it owns the console?
        # Or just `& python` but without capturing output.
        # `& python script.py < input` should work if script reads stdin and writes to console.
        
        # But wait, `reading stdin` consumes the `stdin` stream.
        # Does `msvcrt.getch` read from `stdin` or `conio`? `msvcrt` reads from Console Input directly.
        # So piping JSON into stdin is Safe!
        
        cat $TempIn | python "$ScriptPath"
        
        # Now check if output file exists and has content
        if (Test-Path $Env:EXVS_CONFIG_OUTPUT) {
            $RawResult = Get-Content $Env:EXVS_CONFIG_OUTPUT -Raw
            if ($RawResult) {
                try {
                    $ResultData = $RawResult | ConvertFrom-Json
                    
                    # 4. Save Logic
                    # We have the new state. We must update the stores.
                    
                    # Reconstruct separate stores
                    $NewConfig = @{}
                    $NewSecrets = @{}
                    
                    if ($ResultData.Modules) {
                        foreach ($ModName in $ResultData.Modules.PSObject.Properties.Name) {
                            $ModData = $ResultData.Modules.$ModName
                            
                            # Extract Config
                            if ($ModData.Config) {
                                $NewConfig[$ModName] = $ModData.Config
                            }
                            
                            # Extract Secrets
                            if ($ModData.Secrets) {
                                $NewSecrets[$ModName] = $ModData.Secrets
                            }
                        }
                    }
                    
                    # Save
                    Save-ConfigStore -Config $NewConfig
                    Save-SecretStore -Secrets $NewSecrets
                    
                    Write-Host "`nConfiguration updated successfully." -ForegroundColor Green
                }
                catch {
                    Write-Warning "Failed to parse result from TUI. Changes not saved."
                    Write-Error $_
                }
            }
        }
        
        # Cleanup
        Remove-Item $TempIn -ErrorAction SilentlyContinue
        Remove-Item $TempOut -ErrorAction SilentlyContinue
        $Env:EXVS_CONFIG_OUTPUT = $null
    }
}
