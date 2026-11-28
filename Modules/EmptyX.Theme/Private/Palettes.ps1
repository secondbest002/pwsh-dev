# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Palettes.ps1 :: Theme Palette Registry for EmptyX                          ║
# ║  Provides multiple color themes: Dracula, Nord, Catppuccin, Gruvbox, Serene  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# [1] PALETTE REGISTRY
# ─────────────────────────────────────────────────────────────────────────────

$Script:EXPaletteTheme = "Serene"
$Script:EXPaletteRegistry = @{}
$Script:EXDetailedPaletteRegistry = @{}

$Script:EXTokensPath = Join-Path $PSScriptRoot "Tokens\themes.json"
if (Test-Path -LiteralPath $Script:EXTokensPath) {
    try {
        $RawTokens = Get-Content -LiteralPath $Script:EXTokensPath -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
        if ($RawTokens -and $RawTokens.ContainsKey("themes")) {
            foreach ($ThemeName in $RawTokens["themes"].Keys) {
                $Entry = $RawTokens["themes"][$ThemeName]
                $Prim = $Entry["primitive"]
                $Sem = @{}
                foreach ($SemKey in $Entry["semantic"].Keys) {
                    $Ref = $Entry["semantic"][$SemKey]
                    $Sem[$SemKey] = if ($Prim.ContainsKey($Ref)) { $Prim[$Ref] } else { $Ref }
                }
                $Comp = @{}
                foreach ($CompKey in $Entry["component"].Keys) {
                    $Ref = $Entry["component"][$CompKey]
                    $Comp[$CompKey] = if ($Sem.ContainsKey($Ref)) { $Sem[$Ref] } elseif ($Prim.ContainsKey($Ref)) { $Prim[$Ref] } else { $Ref }
                }
                $Flat = @{
                    primary   = $Sem["brand.primary"]
                    secondary = $Sem["brand.secondary"]
                    accent    = $Sem["brand.accent"]
                    success   = $Sem["status.success"]
                    warning   = $Sem["status.warning"]
                    error     = $Sem["status.error"]
                    text      = $Sem["fg.primary"]
                    muted     = $Sem["fg.muted"]
                }
                if ($Sem.ContainsKey("bg.base")) {
                    $Flat["background"] = $Sem["bg.base"]
                }
                $Script:EXPaletteRegistry[$ThemeName] = $Flat
                $Script:EXDetailedPaletteRegistry[$ThemeName] = @{
                    name        = $ThemeName
                    description = $Entry["description"]
                    primitive   = $Prim
                    semantic    = $Sem
                    component   = $Comp
                    flat        = $Flat
                }
            }
        }
    }
    catch {
        Write-Verbose "Failed to load EXVS tokens.json, using fallback: $_"
    }
}

if ($Script:EXPaletteRegistry.Count -eq 0) {
    $Script:EXPaletteRegistry = @{
        Serene = @{
            primary   = "#7c9cb4"
            secondary = "#b8a9c9"
            accent    = "#88c0d0"
            success   = "#a3be8c"
            warning   = "#ebcb8b"
            error     = "#bf616a"
            text      = "#d8dee9"
            muted     = "#4c566a"
        }
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# [2] PALETTE FUNCTIONS (Set-SerenePalette is defined in Public\Set-SerenePalette.ps1)
# ─────────────────────────────────────────────────────────────────────────────

function Get-SerenePaletteTheme {
    <#
    .SYNOPSIS
    Get the currently active palette theme name.
    #>
    [CmdletBinding()]
    param()
    
    return $Script:EXPaletteTheme
}

function Get-SerenePaletteList {
    <#
    .SYNOPSIS
    List all available palette themes.
    #>
    [CmdletBinding()]
    param()
    
    return $Script:EXPaletteRegistry.Keys | Sort-Object
}

# ─────────────────────────────────────────────────────────────────────────────
# [3] INITIALIZATION
# ─────────────────────────────────────────────────────────────────────────────

# Try to load saved theme from config (graceful degradation during module load)
# Use $null assignment to completely suppress any errors during module scope loading
$_GetEXConfigCmd = Get-Command -Name Get-EXConfig -ErrorAction SilentlyContinue
if ($null -ne $_GetEXConfigCmd) {
    try {
        $SavedTheme = & $_GetEXConfigCmd -Key "Theme.Palette" -ErrorAction SilentlyContinue
        if ($SavedTheme -in $Script:EXPaletteRegistry.Keys) {
            $Script:EXPaletteTheme = $SavedTheme
        }
    }
    catch { Write-Verbose "Saved theme lookup skipped: $_" }
}
