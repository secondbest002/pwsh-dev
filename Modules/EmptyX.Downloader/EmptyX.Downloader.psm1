# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Downloader :: Specialist Media Acquisition System v1.0               ║
# ║  Enterprise-grade downloaders with history, smart sorting, and deduplication ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] DEPENDENCY CHECK
# ─────────────────────────────────────────────────────────────────────────────
$RequiredModules = @('EmptyX.Core', 'EmptyX.Theme')
foreach ($Module in $RequiredModules) {
    if (-not (Get-Module -ListAvailable $Module)) {
        Write-Warning "[Downloader] Required module '$Module' not found. Some features may be limited."
    }
    else {
        Import-Module $Module -ErrorAction SilentlyContinue
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] LOAD PRIVATE MODULES (Core Infrastructure)
# ─────────────────────────────────────────────────────────────────────────────
$PrivateCorePath = Join-Path $PSScriptRoot "Private\Core"
$CoreModules = @(
    "Config.ps1",      # Must load first - others depend on config
    "DLToolResolver.ps1", # Centralized external tool resolution (yt-dlp, gallery-dl, etc.)
    "DLVisuals.ps1",   # Visual layer - load early for other modules
    "History.ps1",     # Depends on config for history path
    "Sorter.ps1",      # Depends on config for sort patterns
    "Registry.ps1",    # Engine discovery system
    "Safety.ps1",      # Safety & Ban Management (Phase 5)
    "Ghost.ps1",       # Ghost Protocol (Stealth Mode)
    "Queue.ps1",       # Parallel download queue (Phase 5)
    "Resume.ps1"       # Resume & retry system (Phase 5)
)

foreach ($Module in $CoreModules) {
    $ModulePath = Join-Path $PrivateCorePath $Module
    if (Test-Path $ModulePath) {
        try {
            . $ModulePath
            Write-Verbose "[Downloader] Loaded: $Module"
        }
        catch {
            Write-Error "[Downloader] FATAL: Failed to load Core module '$Module' - $($_.Exception.Message)" -ErrorAction Stop
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2.5] LOAD PRIVATE HELPERS (Shared Logic)
# ─────────────────────────────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────────────────
# [2.5] LOAD INTERNAL HELPERS
# ─────────────────────────────────────────────────────────────────────────────
$InternalHelpersPath = Join-Path $PSScriptRoot "Private\Helpers"
if (Test-Path $InternalHelpersPath) {
    $HelperFiles = Get-ChildItem -Path $InternalHelpersPath -Filter "*.ps1"
    foreach ($File in $HelperFiles) {
        try {
            . $File.FullName
            Write-Verbose "[Downloader] Loaded helper: $($File.BaseName)"
        }
        catch {
            Write-Warning "[Downloader] Failed to load helper $($File.Name): $($_.Exception.Message)"
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] LOAD ENGINES (Platform Specialists)
# ─────────────────────────────────────────────────────────────────────────────
$EnginesPath = Join-Path $PSScriptRoot "Private\Engines"
if (Test-Path $EnginesPath) {
    # Recurse to find engines in subfolders (e.g., YouTube/, Instagram/)
    $EngineFiles = Get-ChildItem -Path $EnginesPath -Filter "*.ps1" -Recurse -Exclude "_*"
    foreach ($Engine in $EngineFiles) {
        try {
            . $Engine.FullName
            Write-Verbose "[Downloader] Loaded engine: $($Engine.BaseName)"
        }
        catch {
            Write-Warning "[Downloader] CRITICAL: Failed to load engine $($Engine.Name): $($_.Exception.Message)"
            Write-Warning "Trace: $($_.ScriptStackTrace)"
        }
    }
}
else {
    Write-Verbose "[Downloader] No engines found at: $EnginesPath (Core-only mode)"
}

# ─────────────────────────────────────────────────────────────────────────────
# [4] LOAD PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
$PublicPath = Join-Path $PSScriptRoot "Public"
if (Test-Path $PublicPath) {
    $PublicFiles = Get-ChildItem -Path $PublicPath -Filter "*.ps1"
    foreach ($File in $PublicFiles) {
        try {
            . $File.FullName
            Write-Verbose "[Downloader] Loaded public: $($File.BaseName)"
        }
        catch {
            Write-Warning "[Downloader] Failed to load public $($File.Name): $($_.Exception.Message)"
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [5] INITIALIZE MODULE STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:DLModuleRoot = $PSScriptRoot
$Script:DLHelpersPath = Join-Path $PSScriptRoot "Helpers"
$Script:DLInitialized = $false

# Initialize configuration and history on first use
try {
    Initialize-DLConfig
    Initialize-DLHistory
    $Script:DLInitialized = $true

    # Fire initialization event if EmptyX.Core is available
    if (Get-Command Publish-EXEvent -ErrorAction SilentlyContinue) {
        Publish-EXEvent -EventName "DownloaderInitialized" -Data @{
            Version   = "1.0.0"
            Engines   = (Get-DLEngines).Count
            Timestamp = Get-Date
        }
    }
}
catch {
    Write-Warning "[Downloader] Initialization incomplete: $_"
}

# Export-ModuleMember is controlled by manifest's FunctionsToExport.
# This ensures all public-facing functions are exported automatically.
