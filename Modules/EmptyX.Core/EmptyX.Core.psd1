@{
    RootModule        = 'EmptyX.Core.psm1'
    ModuleVersion     = '3.2.0'
    Author            = 'Firda'
    Description       = 'EmptyX Foundation Layer v3 - Auto-Discovery, Events, Telemetry, HealthCheck, Enterprise Primitives'
    
    RequiredModules   = @(
        'EmptyX.Theme'
    )
    
    FunctionsToExport = @(
        # === BOOTSTRAP ===
        'Initialize-EXCore',
        'Get-EXLoadedModules',
        'Test-EXCoreInitialized',
        
        # === EVENT BUS ===
        'Register-EXEvent',
        'Unregister-EXEvent',
        'Publish-EXEvent',
        'Get-EXEventSubscribers',
        'Get-EXEventHistory',
        
        # === LOGGING ===
        'Write-EXLog',
        'Set-EXLogFile',
        'Get-EXLogFile',
        
        # === CONFIGURATION ===
        'Get-EXDataRoot',
        'Get-EXConfig',
        'Set-EXConfig',
        'Get-EXConfigPath',
        'Set-EXConfigPath',
        
        # === VALIDATORS ===
        'Assert-EXPath',
        'Assert-EXUrl',
        
        # === ERROR FACTORY ===
        'New-EXError',
        'Test-EXError',
        'Format-EXError',
        
        # === SAFE EXECUTION ===
        'Invoke-EXSafe',
        'Invoke-EXCommand',
        
        # === TELEMETRY ===
        'Measure-EXFunction',
        'Get-EXMetrics',
        'Reset-EXMetrics',
        'Get-EXUptime',
        
        # === HEALTH CHECK ===
        'Test-EXCore',
        'Invoke-EXWorkspaceDoctor',
        
        # === HELP ===
        'Get-EXHelp',
        'Show-RichHelp',
        
        # === PUBLIC UTILITIES ===
        'Edit-EXModule',
        'Invoke-Elevated',
        'Update-EXProfile',
        'Edit-EXProfile',
        'Show-EXHistory',
        'Hide-File',
        'Show-File',
        'Get-HiddenItem',
        'Watch-File',
        'Start-SleepTimer',
        'Stop-SleepTimer',
        'Get-SleepTimer',
        'Get-SleepTimerStatePath',
        'ConvertTo-SleepDurationMinutes',
        'Invoke-EXGracefulWindowClose'
    )
    
    AliasesToExport   = @(
        'ex-doctor',
        'mod',
        'sudo',
        'reload',
        'rhelp',
        'hide',
        'Unhide-File',
        'unhide',
        'list-hide',
        'watch',
        'sleeptimer',
        'sleep-timer',
        'cancelsleep'
    )
}
