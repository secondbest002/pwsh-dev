# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Bootstrap.ps1 :: Module Auto-Discovery & Initialization Engine              ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Script-scope initialization state
$Script:EXCoreInitialized = $false
$Script:EXLoadedModules = @{}

function Get-EXModuleFiles {
    <#
    .SYNOPSIS
    Discover .ps1 files in a directory (Internal Helper).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [string[]]$Exclude = @()
    )

    if (-not (Test-Path $Path)) {
        Write-Warning "[Bootstrap] Path not found: $Path"
        return @()
    }

    return Get-ChildItem -Path $Path -Filter "*.ps1" -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notin $Exclude }
}

function Initialize-EXModules {
    <#
    .SYNOPSIS
    [DEPRECATED] Dynamically discover and load all .ps1 files.
    .DESCRIPTION
    ⚠️ DEPRECATED: This function runs in FUNCTION SCOPE. Functions defined in loaded
    files will NOT persist after this function ends ("Black Hole" bug - see lesson 001).
    
    Use Get-EXModuleFiles for discovery, then dot-source at MODULE ROOT LEVEL:
    
        $Files = Get-EXModuleFiles -Path $Path
        foreach ($File in $Files) { . $File.FullName }  # At .psm1 root!
    
    This function is preserved for backwards compatibility only.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [ValidateSet("Private", "Public", "Extension")]
        [string]$Type = "Private",

        [Parameter()]
        [string[]]$Exclude = @()
    )

    # ⚠️ DEPRECATION WARNING
    Write-Warning "[Bootstrap] Initialize-EXModules is DEPRECATED (lesson 001: Scope Bug)."
    Write-Warning "[Bootstrap] Functions loaded here may vanish after this function ends."
    Write-Warning "[Bootstrap] Use Get-EXModuleFiles + dot-source at module root level instead."

    $Files = Get-EXModuleFiles -Path $Path -Exclude $Exclude

    foreach ($File in $Files) {
        $ModuleKey = "$Type`:$($File.Name)"
        if ($Script:EXLoadedModules.ContainsKey($ModuleKey)) { continue }

        try {
            . $File.FullName
            $Script:EXLoadedModules[$ModuleKey] = @{
                Path     = $File.FullName
                LoadedAt = Get-Date
                Type     = $Type
            }
            
            if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
                Publish-EXEvent -EventName "ModuleLoaded" -Data @{
                    Name = $File.BaseName
                    Path = $File.FullName
                    Type = $Type
                }
            }
        }
        catch {
            Write-Warning "[Bootstrap] Failed to load $($File.Name): $_"
        }
    }
}

function Get-EXLoadedModules {
    <#
    .SYNOPSIS
    List all modules loaded by the Bootstrap engine.
    .EXAMPLE
    Get-EXLoadedModules
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param()

    return $Script:EXLoadedModules.GetEnumerator() | ForEach-Object {
        [PSCustomObject]@{
            Key      = $_.Key
            Path     = $_.Value.Path
            Type     = $_.Value.Type
            LoadedAt = $_.Value.LoadedAt
        }
    } | Sort-Object LoadedAt
}

function Initialize-EXCore {
    <#
    .SYNOPSIS
    Main initialization entry point for EmptyX.Core.
    .DESCRIPTION
    Orchestrates the loading of all Private and Public modules in the correct order.
    Implements lazy initialization - only runs once per session.
    
    ⚠️ NOTE: This function runs in FUNCTION SCOPE. For full module initialization,
    use Import-Module EmptyX.Core (which loads at .psm1 root level).
    This function is primarily used for force-reloading during development.
    .PARAMETER Force
    If set, reinitializes even if already initialized.
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$Force
    )

    if ($Script:EXCoreInitialized -and -not $Force) {
        Write-Verbose "[Bootstrap] EmptyX.Core already initialized. Use -Force to reinitialize."
        return
    }

    # ⚠️ SCOPE WARNING for Force mode
    if ($Force) {
        Write-Warning "[Bootstrap] Force reinitializing in FUNCTION SCOPE."
        Write-Warning "[Bootstrap] Some functions may not persist. For full reload, use: Import-Module EmptyX.Core -Force"
    }

    $ModuleRoot = Split-Path $PSScriptRoot -Parent
    $PrivatePath = Join-Path $ModuleRoot "Private"
    $PublicPath = Join-Path $ModuleRoot "Public"

    # Load order matters: ErrorFactory -> EventBus -> Others
    $PrivateLoadOrder = @(
        "ErrorFactory.ps1",
        "EventBus.ps1",
        "Logging.ps1",
        "Config.ps1",
        "Validators.ps1",
        "SafeInvoke.ps1"
    )

    # Load ordered private modules first (these are critical dependencies)
    foreach ($FileName in $PrivateLoadOrder) {
        $FilePath = Join-Path $PrivatePath $FileName
        if (Test-Path $FilePath) {
            $ModuleKey = "Private:$FileName"
            if (-not $Script:EXLoadedModules.ContainsKey($ModuleKey)) {
                try {
                    . $FilePath
                    $Script:EXLoadedModules[$ModuleKey] = @{
                        Path     = $FilePath
                        LoadedAt = Get-Date
                        Type     = "Private"
                    }
                }
                catch {
                    Write-Warning "[Bootstrap] Failed to load $FileName`: $_"
                }
            }
        }
    }

    # ─────────────────────────────────────────────────────────────────────────
    # FIX: Inline loading instead of calling Initialize-EXModules (scope trap)
    # Pattern: Discovery-Then-Load at current scope level
    # ─────────────────────────────────────────────────────────────────────────
    
    # Load remaining private modules (extensions)
    $ExtensionFiles = Get-EXModuleFiles -Path $PrivatePath -Exclude ($PrivateLoadOrder + @("Bootstrap.ps1"))
    foreach ($File in $ExtensionFiles) {
        $ModuleKey = "Private:$($File.Name)"
        if (-not $Script:EXLoadedModules.ContainsKey($ModuleKey)) {
            try {
                . $File.FullName
                $Script:EXLoadedModules[$ModuleKey] = @{
                    Path     = $File.FullName
                    LoadedAt = Get-Date
                    Type     = "Private"
                }
            }
            catch {
                Write-Warning "[Bootstrap] Failed to load extension $($File.Name): $_"
            }
        }
    }

    # Load all public modules
    $PublicFiles = Get-EXModuleFiles -Path $PublicPath
    foreach ($File in $PublicFiles) {
        $ModuleKey = "Public:$($File.Name)"
        if (-not $Script:EXLoadedModules.ContainsKey($ModuleKey)) {
            try {
                . $File.FullName
                $Script:EXLoadedModules[$ModuleKey] = @{
                    Path     = $File.FullName
                    LoadedAt = Get-Date
                    Type     = "Public"
                }
            }
            catch {
                Write-Warning "[Bootstrap] Failed to load public $($File.Name): $_"
            }
        }
    }

    $Script:EXCoreInitialized = $true

    # Fire initialization complete event
    if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "CoreInitialized" -Data @{
            ModulesLoaded = $Script:EXLoadedModules.Count
            Timestamp     = Get-Date
        }
    }
}

function Test-EXCoreInitialized {
    <#
    .SYNOPSIS
    Check if EmptyX.Core has been initialized.
    #>
    return $Script:EXCoreInitialized
}
