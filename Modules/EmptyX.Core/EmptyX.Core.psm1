# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Core :: Foundation Layer v3.0                                        ║
# ║  Enterprise-grade primitives with auto-discovery, events, and telemetry.     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] BOOTSTRAP (Must load first - provides auto-discovery)
# ─────────────────────────────────────────────────────────────────────────────
$PrivatePath = Join-Path $PSScriptRoot "Private"
. "$PrivatePath\Bootstrap.ps1"

# ─────────────────────────────────────────────────────────────────────────────
# [2] CORE INITIALIZATION (Ordered loading for dependencies)
# ─────────────────────────────────────────────────────────────────────────────
$CoreModules = @(
    "ErrorFactory.ps1",   # Must be first - others depend on New-EXError
    "EventBus.ps1",       # Must be second - others publish events
    "Logging.ps1",
    "Config.ps1",
    "Validators.ps1",
    "SafeInvoke.ps1",
    "Telemetry.ps1",      # Phase 3
    "HealthCheck.ps1",    # Phase 4
    "Help.ps1"            # Phase 5
)

foreach ($Module in $CoreModules) {
    $ModulePath = Join-Path $PrivatePath $Module
    $ModuleKey = "Private:$Module"
    
    if ((Test-Path $ModulePath) -and -not $Script:EXLoadedModules.ContainsKey($ModuleKey)) {
        try {
            . $ModulePath
            $Script:EXLoadedModules[$ModuleKey] = @{
                Path     = $ModulePath
                LoadedAt = Get-Date
                Type     = "Private"
            }
        }
        catch {
            Write-Warning "[Core] Failed to load $Module`: $_"
        }
    }
}

# Auto-discover additional Private modules (extensions)
$ExtensionFiles = Get-EXModuleFiles -Path $PrivatePath -Exclude ($CoreModules + @("Bootstrap.ps1"))
foreach ($File in $ExtensionFiles) {
    try {
        . $File.FullName
        # Track loaded module (simplified tracking for extensions)
        $Script:EXLoadedModules["Private:$($File.Name)"] = @{ Path = $File.FullName; Type = "Private" }
    }
    catch { Write-Warning "[Core] Failed to load extension $($File.Name): $_" }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] PUBLIC MODULES (User-Facing Utilities)
# ─────────────────────────────────────────────────────────────────────────────
$PublicPath = Join-Path $PSScriptRoot "Public"
$PublicFiles = Get-EXModuleFiles -Path $PublicPath

foreach ($File in $PublicFiles) {
    try {
        . $File.FullName
        $Script:EXLoadedModules["Public:$($File.Name)"] = @{ Path = $File.FullName; Type = "Public" }
    }
    catch { Write-Warning "[Core] Failed to load public module $($File.Name): $_" }
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] APPLICATION ALIASES (Conditional)
# ─────────────────────────────────────────────────────────────────────────────
$AppAliases = @{
    vlc  = 'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe'
    word = 'C:\Program Files\Microsoft Office\Root\Office16\WINWORD.EXE'
}

# Register rhelp alias
Set-Alias -Name rhelp -Value Show-RichHelp -Description "Rich Help Renderer" -ErrorAction SilentlyContinue
Set-Alias -Name 'ex-doctor' -Value Invoke-EXWorkspaceDoctor -Description "EmptyX Workspace Doctor" -ErrorAction SilentlyContinue

# Register simple hide/unhide aliases
Set-Alias -Name hide -Value Hide-File -Description "Hide a file or folder" -ErrorAction SilentlyContinue
Set-Alias -Name 'Unhide-File' -Value Show-File -Description "Unhide a file or folder" -ErrorAction SilentlyContinue
Set-Alias -Name unhide -Value Show-File -Description "Unhide a file or folder" -ErrorAction SilentlyContinue

# Register refined hidden utilities aliases
Set-Alias -Name list-hide -Value Get-HiddenItem -Description "List hidden files and directories" -ErrorAction SilentlyContinue
Set-Alias -Name watch -Value Watch-File -Description "Play media file using VLC or default player" -ErrorAction SilentlyContinue

# Register sleep timer aliases
Set-Alias -Name sleeptimer -Value Start-SleepTimer -Description "Sleep Timer (Close Apps & Shutdown)" -ErrorAction SilentlyContinue
Set-Alias -Name sleep-timer -Value Start-SleepTimer -Description "Sleep Timer (Close Apps & Shutdown)" -ErrorAction SilentlyContinue
Set-Alias -Name cancelsleep -Value Stop-SleepTimer -Description "Cancel active Sleep Timer" -ErrorAction SilentlyContinue

foreach ($Alias in $AppAliases.GetEnumerator()) {
    if (Test-Path $Alias.Value) {
        Set-Alias -Name $Alias.Key -Value $Alias.Value -Scope Global -Description "App: $($Alias.Key)"
    }
}

# Register custom tab completer for hidden files support
$EXHiddenFileCompleter = {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    
    $parentDir = "."
    $filter = "$wordToComplete*"
    if ($wordToComplete -match '^(.*[\\/])([^\\/]*)$') {
        $parentDir = $Matches[1]
        $filter = "$($Matches[2])*"
    }
    
    if (Test-Path $parentDir) {
        Get-ChildItem -Path $parentDir -Filter $filter -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $completionText = $_.FullName
            if ($completionText -match ' ') {
                $completionText = "'$completionText'"
            }
            if ($wordToComplete -notlike '*:*' -and $wordToComplete -notlike '\\*') {
                $completionText = Resolve-Path -Path $_.FullName -Relative -ErrorAction SilentlyContinue
                if ($completionText -match ' ') {
                    $completionText = "'$completionText'"
                }
            }
            [System.Management.Automation.CompletionResult]::new($completionText, $_.Name, 'ProviderItem', $_.FullName)
        }
    }
}

$EXCompleterCommands = @('Get-HiddenItem', 'list-hide', 'Hide-File', 'hide', 'Show-File', 'Unhide-File', 'unhide', 'Watch-File', 'watch')
foreach ($cmd in $EXCompleterCommands) {
    Register-ArgumentCompleter -CommandName $cmd -ParameterName Path -ScriptBlock $EXHiddenFileCompleter -ErrorAction SilentlyContinue
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] LAZY INITIALIZATION
# ─────────────────────────────────────────────────────────────────────────────
if (Get-Command Get-EXConfig -ErrorAction SilentlyContinue) {
    $LogConfig = Get-EXConfig -Key "Logging"
    if ($LogConfig -and $LogConfig.Enabled -and (Get-Command Set-EXLogFile -ErrorAction SilentlyContinue)) {
        Set-EXLogFile -Path $LogConfig.FilePath -Rotate:$LogConfig.Rotate
    }
}

# Mark core as initialized
$Script:EXCoreInitialized = $true

# Fire initialization complete event
if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
    Publish-EXEvent -EventName "CoreInitialized" -Data @{
        Version       = "3.0.0"
        ModulesLoaded = $Script:EXLoadedModules.Count
        Timestamp     = Get-Date
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [6] EXPORTS
# ─────────────────────────────────────────────────────────────────────────────
Export-ModuleMember -Function @(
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
) -Alias @(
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