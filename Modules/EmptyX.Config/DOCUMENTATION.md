# EmptyX.Config - Configuration Management Documentation

> **Version**: 1.0.0  
> **Type**: Configuration Storage Layer  
> **Dependencies**: None

---

## 📋 Overview

EmptyX.Config is a **lightweight configuration management module** that provides centralized storage for all EmptyX module settings. It uses JSON-based storage with automatic file handling and type preservation.

---

## 🎯 Core Features

### Configuration Management
- **Get-EXConfig** - Retrieve configuration values
- **Set-EXConfig** - Store configuration values
- **Remove-EXConfig** - Delete configuration keys
- **Test-EXConfig** - Check if key exists
- **Clear-EXConfig** - Reset all configuration
- **Export-EXConfig** - Export config to file
- **Import-EXConfig** - Import config from file

---

## 📊 Terminal Command Examples

### Basic Usage
```powershell
# Set configuration
Set-EXConfig -Key "Theme.Palette" -Value "Nord"

# Get configuration
$palette = Get-EXConfig -Key "Theme.Palette"
# Returns: "Nord"

# Get nested configuration
$apiKey = Get-EXConfig -Key "Librarian.ApiKey"

# Get all configuration
$allConfig = Get-EXConfig
```

### Complex Values
```powershell
# Store hashtable
Set-EXConfig -Key "Downloader.Settings" -Value @{
    OutputPath = "C:\Downloads"
    SmartSort = $true
    ParallelDownloads = 3
}

# Retrieve hashtable
$settings = Get-EXConfig -Key "Downloader.Settings"
$settings.OutputPath  # "C:\Downloads"

# Store array
Set-EXConfig -Key "Librarian.Engines" -Value @("GeminiAPI", "GeminiCLI", "Ghost")

# Retrieve array
$engines = Get-EXConfig -Key "Librarian.Engines"
```

### Configuration Management
```powershell
# Check if key exists
if (Test-EXConfig -Key "Theme.Palette") {
    Write-Host "Theme configured"
}

# Remove key
Remove-EXConfig -Key "OldSetting"

# Clear all configuration
Clear-EXConfig -Confirm

# Export configuration
Export-EXConfig -Path "C:\Backup\config.json"

# Import configuration
Import-EXConfig -Path "C:\Backup\config.json"
```

---

## 🏗️ Architecture

```
EmptyX.Config
├── Public/
│   ├── Get-EXConfig.ps1
│   ├── Set-EXConfig.ps1
│   ├── Remove-EXConfig.ps1
│   ├── Test-EXConfig.ps1
│   ├── Clear-EXConfig.ps1
│   ├── Export-EXConfig.ps1
│   └── Import-EXConfig.ps1
└── Private/
    └── ConfigHelpers.ps1
```

---

## 📝 Configuration Storage

### Default Location
```
$env:APPDATA\EmptyX\config.json
```

### Example Configuration File
```json
{
  "Theme": {
    "Palette": "Nord",
    "Icons": "NerdFont"
  },
  "Librarian": {
    "ApiKey": "your-api-key",
    "CachePath": "C:\\Cache\\Librarian",
    "EnableGhost": true
  },
  "Downloader": {
    "OutputPath": "C:\\Downloads",
    "SmartSort": true,
    "ParallelDownloads": 3,
    "GhostMode": true
  },
  "Logging": {
    "Enabled": true,
    "FilePath": "C:\\Logs\\emptyx.log",
    "Rotate": true
  }
}
```

---

## 🔧 Configuration Keys

### EmptyX.Theme
- `Theme.Palette` - Active color theme
- `Theme.Icons` - Icon set (NerdFont)

### EmptyX.Librarian
- `Librarian.ApiKey` - Gemini API key
- `Librarian.CachePath` - Documentation cache
- `Librarian.EnableGhost` - Ghost mode enabled
- `Librarian.EnableAnalytics` - Analytics enabled

### EmptyX.Downloader
- `Downloader.OutputPath` - Default download path
- `Downloader.SmartSort` - Auto-organize downloads
- `Downloader.EnableHistory` - History tracking
- `Downloader.GhostMode` - Stealth mode
- `Downloader.ParallelDownloads` - Concurrent downloads
- `Downloader.CookiesPath` - Cookies file path

### EmptyX.Core
- `Logging.Enabled` - Enable logging
- `Logging.FilePath` - Log file path
- `Logging.Rotate` - Rotate logs

---

## 🚀 Quick Start

```powershell
# Import module
Import-Module EmptyX.Config

# Set configuration
Set-EXConfig -Key "Theme.Palette" -Value "Dracula"

# Get configuration
Get-EXConfig -Key "Theme.Palette"

# View all configuration
Get-EXConfig | ConvertTo-Json -Depth 5
```

---

## 📊 Features

### Type Preservation
Automatically preserves data types:
- **Strings**: `"value"`
- **Numbers**: `123`, `45.67`
- **Booleans**: `$true`, `$false`
- **Arrays**: `@(1, 2, 3)`
- **Hashtables**: `@{key="value"}`

### Nested Keys
Supports dot notation for nested values:
```powershell
Set-EXConfig -Key "Module.SubModule.Setting" -Value "value"
```

### Automatic File Handling
- **Auto-Create**: Creates config file if missing
- **Auto-Save**: Saves after every change
- **Auto-Load**: Loads on first access
- **Thread-Safe**: Handles concurrent access

### Backup & Restore
```powershell
# Backup before major changes
Export-EXConfig -Path "C:\Backup\config-$(Get-Date -Format 'yyyyMMdd').json"

# Restore from backup
Import-EXConfig -Path "C:\Backup\config-20260109.json"
```

---

## 🛡️ Safety Features

- **Validation**: Validates keys and values
- **Error Handling**: Graceful failure on corruption
- **Backup**: Auto-backup before clear
- **Confirmation**: Prompts for destructive operations

---

## 🎯 Integration

Used by all EmptyX modules:
```powershell
# EmptyX.Theme
$palette = Get-EXConfig -Key "Theme.Palette"
Set-SerenePalette -Theme $palette

# EmptyX.Librarian
$apiKey = Get-EXConfig -Key "Librarian.ApiKey"
Initialize-LibrarianBrain -ApiKey $apiKey

# EmptyX.Downloader
$outputPath = Get-EXConfig -Key "Downloader.OutputPath"
Get-YouTube -Url $url -OutputPath $outputPath
```

---

**Total Functions**: 7  
**Storage**: JSON-based  
**Location**: `$env:APPDATA\EmptyX\config.json`  
**Module Type**: Configuration Layer
