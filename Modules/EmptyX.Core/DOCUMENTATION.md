# EmptyX.Core - Foundation Layer Documentation

> **Version**: 3.0.0  
> **Type**: Foundation/Infrastructure Module  
> **Dependencies**: None (base module)

---

## 📋 Overview

EmptyX.Core is the **foundation layer** of the EmptyX ecosystem, providing enterprise-grade primitives with auto-discovery, event bus, configuration management, logging, telemetry, and health checking.

---

## 🎯 Core Features

### 1️⃣ **Bootstrap & Module Discovery**
- `Initialize-EXCore` - Initialize core systems
- `Get-EXLoadedModules` - List all loaded modules
- `Test-EXCoreInitialized` - Check if core is ready

### 2️⃣ **Event Bus System**
- `Register-EXEvent` - Subscribe to events
- `Unregister-EXEvent` - Unsubscribe from events
- `Publish-EXEvent` - Publish events to subscribers
- `Get-EXEventSubscribers` - List event subscribers
- `Get-EXEventHistory` - View event history

### 3️⃣ **Logging System**
- `Write-EXLog` - Write structured logs
- `Set-EXLogFile` - Configure log file path
- `Get-EXLogFile` - Get current log file

### 4️⃣ **Configuration Management**
- `Get-EXDataRoot` - Returns canonical EmptyX data root directory
- `Get-EXConfig` - Retrieve configuration values
- `Set-EXConfig` - Update configuration values
- `Get-EXConfigPath` - Get config file path
- `Set-EXConfigPath` - Change config file location

### 5️⃣ **Validators**
- `Assert-EXPath` - Validate file/directory paths
- `Assert-EXUrl` - Validate URLs

### 6️⃣ **Error Factory**
- `New-EXError` - Create structured error objects
- `Test-EXError` - Check if object is an EX error
- `Format-EXError` - Format errors for display

### 7️⃣ **Safe Execution**
- `Invoke-EXSafe` - Execute code with error handling
- `Invoke-EXCommand` - Execute commands safely

### 8️⃣ **Telemetry & Metrics**
- `Measure-EXFunction` - Measure function performance
- `Get-EXMetrics` - Retrieve performance metrics
- `Reset-EXMetrics` - Clear metrics
- `Get-EXUptime` - Get module uptime

### 9️⃣ **Health Check**
- `Test-EXCore` - Run comprehensive health check

### 🔟 **Help System**
- `Get-EXHelp` - Get contextual help

---

## 🛠️ Public Utilities

| Function | Alias | Description | Example |
|----------|-------|-------------|---------|
| `Hide-File` / `Show-File` | `hide` / `unhide` | Hide or unhide files and folders | `hide secret.txt` |
| `Get-HiddenItem` | `list-hide` | List hidden items in a directory | `list-hide .` |
| `Watch-File` | `watch` | Play media file via VLC or default player | `watch video.mp4` |
| `Start-SleepTimer` | `sleeptimer` | Schedule timed shutdown/sleep | `sleeptimer 30m` |
| `Edit-EXModule` | `mod` | Open module in editor | `mod EmptyX.Core` |
| `Invoke-Elevated` | `sudo` | Run command as admin | `sudo Install-Module PSReadLine` |
| `Update-EXProfile` | `reload` | Reload PowerShell profile | `reload` |
| `Edit-EXProfile` | - | Edit PowerShell profile | `Edit-EXProfile` |
| `Show-EXHistory` | - | Show command history | `Show-EXHistory` |

---

## 📊 Terminal Command Examples

### Event Bus Usage
```powershell
# Subscribe to events
Register-EXEvent -EventName "DownloadComplete" -ScriptBlock {
    param($Data)
    Write-Host "Downloaded: $($Data.FileName)"
}

# Publish event
Publish-EXEvent -EventName "DownloadComplete" -Data @{
    FileName = "video.mp4"
    Size = "45 MB"
}

# View event history
Get-EXEventHistory | Select-Object -Last 10
```

### Configuration Management
```powershell
# Get configuration
$logPath = Get-EXConfig -Key "Logging.FilePath"

# Set configuration
Set-EXConfig -Key "Theme.Palette" -Value "Nord"

# Get all config
Get-EXConfig
```

### Logging
```powershell
# Write log
Write-EXLog -Message "Operation completed" -Level "Info"

# Configure log file
Set-EXLogFile -Path "C:\Logs\emptyx.log" -Rotate

# Get log file
Get-EXLogFile
```

### Telemetry
```powershell
# Measure function performance
Measure-EXFunction -Name "Get-Instagram" -ScriptBlock {
    Get-Instagram -Url "https://instagram.com/p/abc123"
}

# Get metrics
Get-EXMetrics | Format-Table

# Get uptime
Get-EXUptime
```

### Safe Execution
```powershell
# Execute with error handling
Invoke-EXSafe -ScriptBlock {
    Get-Content "file.txt"
} -OnError {
    Write-Host "File not found"
}

# Execute command safely
Invoke-EXCommand -Command "git status" -WorkingDirectory "C:\Projects"
```

### Health Check
```powershell
# Run health check
Test-EXCore

# Output:
# ✓ Core initialized
# ✓ Event bus active
# ✓ Configuration loaded
# ✓ Logging enabled
```

---

## 🏗️ Architecture

```
EmptyX.Core
├── Private/
│   ├── Bootstrap.ps1      # Auto-discovery engine
│   ├── ErrorFactory.ps1   # Error handling
│   ├── EventBus.ps1       # Event system
│   ├── Logging.ps1        # Logging engine
│   ├── Config.ps1         # Configuration
│   ├── Validators.ps1     # Input validation
│   ├── SafeInvoke.ps1     # Safe execution
│   ├── Telemetry.ps1      # Performance tracking
│   ├── HealthCheck.ps1    # Health monitoring
│   └── Help.ps1           # Help system
└── Public/
    ├── Trash.ps1          # Recycle bin utility
    ├── Sudo.ps1           # Elevation utility
    ├── Profile.ps1        # Profile management
    ├── ModuleEditor.ps1   # Module editing
    └── History.ps1        # Command history
```

---

## 🔄 Initialization Flow

1. **Bootstrap** loads first (provides auto-discovery)
2. **Core modules** load in dependency order:
   - ErrorFactory (others depend on New-EXError)
   - EventBus (others publish events)
   - Logging, Config, Validators, SafeInvoke
   - Telemetry, HealthCheck, Help
3. **Extension modules** auto-discovered and loaded
4. **Public functions** loaded
5. **Application aliases** registered (vlc, word)
6. **Lazy initialization** (logging config)
7. **CoreInitialized event** published

---

## 📝 Design Philosophy

- **Zero Dependencies**: Core module has no external dependencies
- **Auto-Discovery**: Automatically finds and loads modules
- **Event-Driven**: Loosely coupled via event bus
- **Fail-Safe**: Graceful degradation if components fail
- **Performance Tracked**: All operations can be measured
- **Health Monitored**: Built-in health checking

---

## 🚀 Quick Start

```powershell
# Import module
Import-Module EmptyX.Core

# Check initialization
Test-EXCoreInitialized

# View loaded modules
Get-EXLoadedModules

# Run health check
Test-EXCore

# Get help
Get-EXHelp -Topic "EventBus"
```

---

**Total Functions**: 35  
**Aliases**: 6 (trash, mod, sudo, reload, vlc, word)  
**Module Type**: Foundation Layer
