# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EmptyX.Librarian :: The Universal Knowledge Keeper                          ║
# ║  AI-powered documentation reader and chat assistant.                         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [0] DEPENDENCY CHECK (Strict - EmptyX.Theme is REQUIRED)
# ─────────────────────────────────────────────────────────────────────────────
$ThemeModule = Get-Module -ListAvailable EmptyX.Theme
if (-not $ThemeModule) {
    throw "[EmptyX.Librarian] FATAL: EmptyX.Theme is required. Install it first."
}

try {
    Import-Module EmptyX.Theme -ErrorAction Stop
    Write-Verbose "[EmptyX.Librarian] EmptyX.Theme loaded successfully."
}
catch {
    throw "[EmptyX.Librarian] FATAL: Failed to load EmptyX.Theme: $_"
}

# ─────────────────────────────────────────────────────────────────────────────
# [1] LOAD INTERNAL MODULES (Ordered for Dependencies)
# ─────────────────────────────────────────────────────────────────────────────
$InternalModules = @(
    "LibrarianConfig.ps1",   # Configuration & API Key
    "LibrarianContext.ps1",  # [NEW] Context Generator
    "LibrarianLogic.ps1",    # Query parsing & matching
    "LibrarianAnalytics.ps1",# [NEW] Analytics Engine (Frequency, Chains, Suggestions)
    "LibrarianDocs.ps1",     # [NEW] External Docs Fetcher (Stack Overflow, MS Learn)
    "LibrarianOutput.ps1",   # EXVS rendering wrappers
    "LibrarianGhost.ps1",    # [NEW] Ghost Engine (Invisible Librarian)
    "Engines/GeminiCLI.ps1", # [NEW] Local GEMINI Engine (Must load before Brain)
    "LibrarianBrain.ps1"     # AI Engine (Gemini API)
)

foreach ($Module in $InternalModules) {
    $ModulePath = Join-Path $PSScriptRoot "Internal\$Module"
    if (Test-Path $ModulePath) {
        try {
            . $ModulePath
            Write-Verbose "[EmptyX.Librarian] Loaded: $Module"
        }
        catch {
            Write-Warning "[EmptyX.Librarian] Failed to load internal file: $Module - $_"
        }
    }
    else {
        Write-Verbose "[EmptyX.Librarian] Internal file not found (stub): $Module"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] LOAD PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
$PublicFiles = Get-ChildItem -Path "$PSScriptRoot\Public\*.ps1" -ErrorAction SilentlyContinue
foreach ($File in $PublicFiles) {
    try {
        . $File.FullName
        Write-Verbose "[EmptyX.Librarian] Loaded public: $($File.Name)"
    }
    catch {
        Write-Warning "[EmptyX.Librarian] Failed to load public file: $($File.Name) - $_"
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] ALIASES
# ─────────────────────────────────────────────────────────────────────────────
Set-Alias -Name 'lib' -Value 'Ask-Librarian' -Scope Global -Force
Set-Alias -Name 'ask-lib' -Value 'Ask-Librarian' -Scope Global -Force
Set-Alias -Name 'libchat' -Value 'Enter-LibrarianChat' -Scope Global -Force
Set-Alias -Name 'libthink' -Value 'Invoke-LibrarianThink' -Scope Global -Force
Set-Alias -Name 'libinsights' -Value 'Get-LibrarianInsights' -Scope Global -Force
Set-Alias -Name 'libchains' -Value 'Get-LibrarianChains' -Scope Global -Force
Set-Alias -Name 'libdocs' -Value 'Search-LibrarianDocs' -Scope Global -Force
Set-Alias -Name 'libsuggest' -Value 'Get-LibrarianSuggestion' -Scope Global -Force

Write-Verbose "[EmptyX.Librarian] Module loaded successfully."

