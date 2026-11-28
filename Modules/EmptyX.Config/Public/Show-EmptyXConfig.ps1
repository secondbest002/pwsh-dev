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
            $Env:EXVS_CONFIG_OUTPUT = $TempOut

            # Pipe JSON directly via stdin to avoid writing plaintext secrets to %TEMP%
            $JsonInput | & python "$ScriptPath"

            if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $TempOut)) {
                $RawResult = Get-Content -LiteralPath $TempOut -Raw
                if ($RawResult) {
                    try {
                        $ResultData = $RawResult | ConvertFrom-Json -AsHashtable

                        # 4. Save Logic
                        $NewConfig = @{}
                        $NewSecrets = @{}

                        if ($ResultData -is [hashtable] -and $ResultData.ContainsKey('Modules') -and $ResultData['Modules'] -is [hashtable]) {
                            foreach ($ModName in $ResultData['Modules'].Keys) {
                                $ModData = $ResultData['Modules'][$ModName]
                                if ($ModData -is [hashtable]) {
                                    if ($ModData.ContainsKey('Config') -and $ModData['Config'] -is [hashtable]) {
                                        $NewConfig[$ModName] = @{}
                                        foreach ($K in $ModData['Config'].Keys) {
                                            $NewConfig[$ModName][$K] = $ModData['Config'][$K]
                                        }
                                    }
                                    if ($ModData.ContainsKey('Secrets') -and $ModData['Secrets'] -is [hashtable]) {
                                        $NewSecrets[$ModName] = @{}
                                        foreach ($K in $ModData['Secrets'].Keys) {
                                            $NewSecrets[$ModName][$K] = $ModData['Secrets'][$K]
                                        }
                                    }
                                }
                            }
                        }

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
        }
        finally {
            if ($TempOut -and (Test-Path -LiteralPath $TempOut)) {
                try {
                    Set-Content -LiteralPath $TempOut -Value '' -NoNewline -ErrorAction SilentlyContinue
                }
                catch {
                    Write-Verbose "Failed to scrub temp output file: $_"
                }
                Remove-Item -LiteralPath $TempOut -Force -ErrorAction SilentlyContinue
            }
            Remove-Item -Path Env:EXVS_CONFIG_OUTPUT -ErrorAction SilentlyContinue
        }
    }
}
