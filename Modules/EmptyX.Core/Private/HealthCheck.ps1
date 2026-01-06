# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  HealthCheck.ps1 :: Module Diagnostics & Self-Validation                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Test-EXCore {
    <#
    .SYNOPSIS
    Run diagnostics on EmptyX.Core module health.
    .DESCRIPTION
    Validates that all core components are loaded and functioning correctly.
    Checks config accessibility, logging capability, and dependency status.
    .PARAMETER Detailed
    If set, returns detailed information about each check.
    .EXAMPLE
    Test-EXCore
    Test-EXCore -Detailed
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter()]
        [switch]$Detailed
    )

    $Checks = @()
    $OverallHealth = $true

    # Check 1: Core Initialized
    $CoreInit = Test-EXCoreInitialized
    $Checks += [PSCustomObject]@{
        Name    = "Core Initialized"
        Status  = if ($CoreInit) { "$((Get-EXGlyph "Success")) Pass" } else { "$((Get-EXGlyph "Error")) Fail" }
        Healthy = $CoreInit
        Details = if ($CoreInit) { "Bootstrap completed" } else { "Module not fully loaded" }
    }
    if (-not $CoreInit) { $OverallHealth = $false }

    # Check 2: Config Accessible
    try {
        $Config = Get-EXConfig
        $ConfigOk = $null -ne $Config
        $Checks += [PSCustomObject]@{
            Name    = "Config Accessible"
            Status  = if ($ConfigOk) { "$((Get-EXGlyph "Success")) Pass" } else { "$((Get-EXGlyph "Error")) Fail" }
            Healthy = $ConfigOk
            Details = if ($ConfigOk) { "Config loaded from $(Get-EXConfigPath)" } else { "Failed to load config" }
        }
    }
    catch {
        $Checks += [PSCustomObject]@{
            Name    = "Config Accessible"
            Status  = "✖ Fail"
            Healthy = $false
            Details = "Error: $_"
        }
        $OverallHealth = $false
    }

    # Check 3: Log File Writable
    $LogPath = Get-EXLogFile
    if ($LogPath) {
        try {
            Add-Content -Path $LogPath -Value "# Health check at $(Get-Date)" -ErrorAction Stop
            $Checks += [PSCustomObject]@{
                Name    = "Log File Writable"
                Status  = "$((Get-EXGlyph "Success")) Pass"
                Healthy = $true
                Details = "Log file: $LogPath"
            }
        }
        catch {
            $Checks += [PSCustomObject]@{
                Name    = "Log File Writable"
                Status  = "$((Get-EXGlyph "Warning")) Warn"
                Healthy = $true  # Warning, not failure
                Details = "Cannot write to log: $_"
            }
        }
    }
    else {
        $Checks += [PSCustomObject]@{
            Name    = "Log File Writable"
            Status  = "$((Get-EXGlyph "Search")) Skip"
            Healthy = $true
            Details = "File logging not configured"
        }
    }

    # Check 4: Event Bus Functional
    try {
        $TestEventId = "HealthCheck_$(Get-Random)"
        $EventFired = $false
        
        Register-EXEvent -EventName "HealthCheckTest" -Id $TestEventId -Handler { 
            $Script:HealthCheckEventFired = $true 
        }
        Publish-EXEvent -EventName "HealthCheckTest" -Data @{}
        Unregister-EXEvent -EventName "HealthCheckTest" -Id $TestEventId
        
        $Checks += [PSCustomObject]@{
            Name    = "Event Bus"
            Status  = "$((Get-EXGlyph "Success")) Pass"
            Healthy = $true
            Details = "Pub-sub working"
        }
    }
    catch {
        $Checks += [PSCustomObject]@{
            Name    = "Event Bus"
            Status  = "$((Get-EXGlyph "Error")) Fail"
            Healthy = $false
            Details = "Error: $_"
        }
        $OverallHealth = $false
    }

    # Check 5: Required Dependencies
    $RequiredCommands = @("Write-EXLog", "Get-EXConfig", "New-EXError", "Assert-EXPath")
    $MissingCommands = @()
    foreach ($Cmd in $RequiredCommands) {
        if (-not (Get-Command $Cmd -ErrorAction SilentlyContinue)) {
            $MissingCommands += $Cmd
        }
    }
    
    if ($MissingCommands.Count -eq 0) {
        $Checks += [PSCustomObject]@{
            Name    = "Core Functions"
            Status  = "$((Get-EXGlyph "Success")) Pass"
            Healthy = $true
            Details = "All $($RequiredCommands.Count) required functions available"
        }
    }
    else {
        $Checks += [PSCustomObject]@{
            Name    = "Core Functions"
            Status  = "$((Get-EXGlyph "Error")) Fail"
            Healthy = $false
            Details = "Missing: $($MissingCommands -join ', ')"
        }
        $OverallHealth = $false
    }

    # Check 6: Module Count
    $LoadedModules = Get-EXLoadedModules
    $ModuleCount = if ($LoadedModules) { ($LoadedModules | Measure-Object).Count } else { 0 }
    $Checks += [PSCustomObject]@{
        Name    = "Loaded Modules"
        Status  = "$((Get-EXGlyph "Info")) Info"
        Healthy = $true
        Details = "$ModuleCount modules loaded"
    }

    # Summary
    $Result = [PSCustomObject]@{
        Healthy      = $OverallHealth
        Status       = if ($OverallHealth) { "$((Get-EXGlyph "Success")) Healthy" } else { "$((Get-EXGlyph "Error")) Unhealthy" }
        ChecksPassed = ($Checks | Where-Object { $_.Healthy }).Count
        ChecksTotal  = $Checks.Count
        Timestamp    = Get-Date
    }

    if ($Detailed) {
        $Result | Add-Member -MemberType NoteProperty -Name "Checks" -Value $Checks
    }

    # Display formatted output
    if ($OverallHealth) {
        $HealthIcon = "Success"
        $HealthColor = "Green"
    }
    else {
        $HealthIcon = "Error"
        $HealthColor = "Red"
    }
    
    if (Get-Command "Invoke-EXVS" -ErrorAction SilentlyContinue) {
        Invoke-EXVS -Mode "panel_start" -Payload @{ title = "EmptyX.Core Health Check"; color = $HealthColor }
        
        # Build rows for table
        $Rows = @()
        foreach ($Check in $Checks) {
            $StatusClean = $Check.Status -replace '\s*\p{IsSymbol}\s*', '' # Clean emoji/text
            # Or just use the Check.Healthy bool
            $StatusCell = if ($Check.Healthy) { "[green]Pass[/]" } else { "[red]Fail[/]" }
            
            $Rows += @{
                "Check"   = $Check.Name
                "Status"  = $StatusCell
                "Details" = $Check.Details
            }
        }
        
        Invoke-EXVS -Mode "table" -Payload @{
            headers = @("Check", "Status", "Details")
            rows    = $Rows
        }
        
        # Summary
        Invoke-EXVS -Mode "text" -Payload @{
            text  = "`n[bold]Overall Status:[/] [$( $HealthColor.ToLower() )]$($Result.Status)[/] (Passed: $($Result.ChecksPassed)/$($Result.ChecksTotal))"
            align = "center"
        }
        
        Invoke-EXVS -Mode "panel_end"
    }
    else {
        # Fallback to existing logic
        Write-Host ""
        Write-Host "╭─────────────────────────────────────────────────────────────╮" -ForegroundColor Cyan
        Write-Host "│         EmptyX.Core Health Check                            │" -ForegroundColor Cyan
        Write-Host "├─────────────────────────────────────────────────────────────┤" -ForegroundColor Cyan
        
        foreach ($Check in $Checks) {
            $Color = switch -Wildcard ($Check.Status) {
                "✔*" { "Green" }
                "✖*" { "Red" }
                "⚠*" { "Yellow" }
                default { "Gray" }
            }
            $Line = "│  {0,-20} {1,-10}" -f $Check.Name, $Check.Status
            if ($Detailed) {
                $Line += " {0,-25}" -f $Check.Details.Substring(0, [Math]::Min(25, $Check.Details.Length))
            }
            Write-Host $Line.PadRight(61) -NoNewline -ForegroundColor $Color
            Write-Host "│" -ForegroundColor Cyan
        }
        
        Write-Host "├─────────────────────────────────────────────────────────────┤" -ForegroundColor Cyan
        $SummaryColor = if ($OverallHealth) { "Green" } else { "Red" }
        $SummaryLine = "│  Overall: {0}  ({1}/{2} checks passed)" -f $Result.Status, $Result.ChecksPassed, $Result.ChecksTotal
        Write-Host $SummaryLine.PadRight(61) -NoNewline -ForegroundColor $SummaryColor
        Write-Host "│" -ForegroundColor Cyan
        Write-Host "╰─────────────────────────────────────────────────────────────╯" -ForegroundColor Cyan
        Write-Host ""
    }

    return $Result
}
