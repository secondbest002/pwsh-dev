# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Help.ps1 :: Meta-Help System for EmptyX.Core                                ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Get-EXHelp {
    <#
    .SYNOPSIS
    Display help for all EmptyX.Core primitives.
    .DESCRIPTION
    Lists all available functions from EmptyX.Core with categorized groupings,
    brief descriptions, and usage examples.
    .PARAMETER Category
    Filter by category: Logging, Config, Validators, Error, SafeExec, Events, Telemetry, Utilities.
    .PARAMETER Name
    Get detailed help for a specific function.
    .EXAMPLE
    Get-EXHelp
    Get-EXHelp -Category Logging
    Get-EXHelp -Name Write-EXLog
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("Logging", "Config", "Validators", "Error", "SafeExec", "Events", "Telemetry", "Health", "Bootstrap", "Utilities", "All")]
        [string]$Category = "All",

        [Parameter()]
        [string]$Name
    )

    # If specific function name requested, delegate to Get-Help
    if ($Name) {
        Get-Help $Name -Detailed
        return
    }

    # Function catalog with categories and descriptions
    $Catalog = @(
        # Bootstrap
        [PSCustomObject]@{ Category = "Bootstrap"; Name = "Initialize-EXModules"; Alias = ""; Description = "Auto-discover and load .ps1 files from a directory" }
        [PSCustomObject]@{ Category = "Bootstrap"; Name = "Initialize-EXCore"; Alias = ""; Description = "Main initialization entry point" }
        [PSCustomObject]@{ Category = "Bootstrap"; Name = "Get-EXLoadedModules"; Alias = ""; Description = "List all loaded module files" }
        [PSCustomObject]@{ Category = "Bootstrap"; Name = "Test-EXCoreInitialized"; Alias = ""; Description = "Check if Core is fully initialized" }
        
        # Events
        [PSCustomObject]@{ Category = "Events"; Name = "Register-EXEvent"; Alias = ""; Description = "Subscribe to an event" }
        [PSCustomObject]@{ Category = "Events"; Name = "Unregister-EXEvent"; Alias = ""; Description = "Unsubscribe from an event" }
        [PSCustomObject]@{ Category = "Events"; Name = "Publish-EXEvent"; Alias = ""; Description = "Fire an event to subscribers" }
        [PSCustomObject]@{ Category = "Events"; Name = "Get-EXEventSubscribers"; Alias = ""; Description = "List registered handlers" }
        [PSCustomObject]@{ Category = "Events"; Name = "Get-EXEventHistory"; Alias = ""; Description = "View recent events" }
        
        # Logging
        [PSCustomObject]@{ Category = "Logging"; Name = "Write-EXLog"; Alias = ""; Description = "Write structured log message" }
        [PSCustomObject]@{ Category = "Logging"; Name = "Set-EXLogFile"; Alias = ""; Description = "Configure file logging with rotation" }
        [PSCustomObject]@{ Category = "Logging"; Name = "Get-EXLogFile"; Alias = ""; Description = "Get current log file path" }
        
        # Config
        [PSCustomObject]@{ Category = "Config"; Name = "Get-EXConfig"; Alias = ""; Description = "Read config with dot-notation keys" }
        [PSCustomObject]@{ Category = "Config"; Name = "Set-EXConfig"; Alias = ""; Description = "Update and persist config value" }
        [PSCustomObject]@{ Category = "Config"; Name = "Get-EXConfigPath"; Alias = ""; Description = "Get config file path" }
        [PSCustomObject]@{ Category = "Config"; Name = "Set-EXConfigPath"; Alias = ""; Description = "Override config file path" }
        
        # Validators
        [PSCustomObject]@{ Category = "Validators"; Name = "Assert-EXPath"; Alias = ""; Description = "Validate path exists, optionally create" }
        [PSCustomObject]@{ Category = "Validators"; Name = "Assert-EXUrl"; Alias = ""; Description = "Validate URL format and reachability" }
        
        # Error
        [PSCustomObject]@{ Category = "Error"; Name = "New-EXError"; Alias = ""; Description = "Create standardized error object" }
        [PSCustomObject]@{ Category = "Error"; Name = "Test-EXError"; Alias = ""; Description = "Check if object is an EXError" }
        [PSCustomObject]@{ Category = "Error"; Name = "Format-EXError"; Alias = ""; Description = "Display formatted error" }
        
        # SafeExec
        [PSCustomObject]@{ Category = "SafeExec"; Name = "Invoke-EXSafe"; Alias = ""; Description = "Execute with retry and timeout" }
        [PSCustomObject]@{ Category = "SafeExec"; Name = "Invoke-EXCommand"; Alias = ""; Description = "Run external command safely" }
        
        # Telemetry
        [PSCustomObject]@{ Category = "Telemetry"; Name = "Measure-EXFunction"; Alias = ""; Description = "Track execution time" }
        [PSCustomObject]@{ Category = "Telemetry"; Name = "Get-EXMetrics"; Alias = ""; Description = "View performance statistics" }
        [PSCustomObject]@{ Category = "Telemetry"; Name = "Reset-EXMetrics"; Alias = ""; Description = "Clear collected metrics" }
        [PSCustomObject]@{ Category = "Telemetry"; Name = "Get-EXUptime"; Alias = ""; Description = "Get module uptime" }
        
        # Health
        [PSCustomObject]@{ Category = "Health"; Name = "Test-EXCore"; Alias = ""; Description = "Run diagnostic health check" }
        
        # Utilities
        [PSCustomObject]@{ Category = "Utilities"; Name = "Hide-File"; Alias = "hide"; Description = "Hide file or directory" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Show-File"; Alias = "unhide"; Description = "Unhide file or directory" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Get-HiddenItem"; Alias = "list-hide"; Description = "List hidden files and folders" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Watch-File"; Alias = "watch"; Description = "Play media file via VLC or default player" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Start-SleepTimer"; Alias = "sleeptimer"; Description = "Schedule system sleep or shutdown" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Stop-SleepTimer"; Alias = "cancelsleep"; Description = "Cancel active sleep timer" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Show-RichHelp"; Alias = "rhelp"; Description = "Render Markdown/syntax help via Rich" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Edit-EXModule"; Alias = "mod"; Description = "Edit module with FZF picker" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Invoke-Elevated"; Alias = "sudo"; Description = "Run as Administrator" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Update-EXProfile"; Alias = "reload"; Description = "Reload PowerShell profile" }
        [PSCustomObject]@{ Category = "Utilities"; Name = "Edit-EXProfile"; Alias = ""; Description = "Open profile in editor" }
    )

    # Filter by category
    $Filtered = if ($Category -eq "All") {
        $Catalog
    }
    else {
        $Catalog | Where-Object { $_.Category -eq $Category }
    }

    # Display
    if (Get-Command Write-SereneList -ErrorAction SilentlyContinue) {
        # EXVS Path (Rich Tree)
        $TreeData = @{}
        foreach ($Cat in ($Filtered | Select-Object -ExpandProperty Category -Unique)) {
            $CatItems = $Filtered | Where-Object { $_.Category -eq $Cat }
            $SubDict = [ordered]@{}
            foreach ($Item in $CatItems) {
                # Add alias to key if present
                $Key = if ($Item.Alias) { "$($Item.Name) ($($Item.Alias))" } else { $Item.Name }
                $SubDict[$Key] = $Item.Description
            }
            $TreeData[$Cat] = $SubDict
        }

        Write-SereneList -Title "EmptyX.Core Function Reference" -Items $TreeData -Icon "Code"
        Write-SereneLog -Message "Use: Get-EXHelp -Name <Function> for details" -Style "Muted" -Indent 1
    }
    else {
        # Legacy Path (Fallback if Theme not loaded)
        Write-Host ""
        Write-Host "╭─────────────────────────────────────────────────────────────────────────────╮" -ForegroundColor Cyan
        Write-Host "│                       EmptyX.Core v3.0 - Function Reference                │" -ForegroundColor Cyan
        Write-Host "╰─────────────────────────────────────────────────────────────────────────────╯" -ForegroundColor Cyan
        Write-Host ""
    
        $CurrentCategory = ""
        foreach ($Item in $Filtered) {
            if ($Item.Category -ne $CurrentCategory) {
                $CurrentCategory = $Item.Category
                Write-Host "  [$CurrentCategory]" -ForegroundColor Yellow
            }
            
            $AliasStr = if ($Item.Alias) { " ($($Item.Alias))" } else { "" }
            $NameWithAlias = "{0}{1}" -f $Item.Name, $AliasStr
            Write-Host ("    {0,-35} {1}" -f $NameWithAlias, $Item.Description) -ForegroundColor White
        }
    
        Write-Host ""
        Write-Host "  Use: Get-EXHelp -Name <FunctionName> for detailed help" -ForegroundColor DarkGray
        Write-Host ""
    }
}
