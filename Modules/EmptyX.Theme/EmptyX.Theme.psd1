@{
    RootModule        = 'EmptyX.Theme.psm1'
    ModuleVersion     = '3.0.0'
    GUID              = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author            = 'Firda'
    Description       = 'EXVS (EmptyX Visual System) v3 - Smart Rendering + Analytics + Dashboards'
    PowerShellVersion = '5.1'
    
    # PSGallery Metadata
    PrivateData       = @{
        PSData = @{
            Tags       = @('Terminal', 'UI', 'Rich', 'TUI', 'Visualization', 'Theme', 'NerdFonts')
            ProjectUri = 'https://github.com/firda/EmptyX.Theme'
            LicenseUri = 'https://github.com/firda/EmptyX.Theme/blob/main/LICENSE'
        }
    }
    
    # CRITICAL: This list MUST be updated when adding new functions to the .psm1
    # The manifest export list takes precedence over Export-ModuleMember in .psm1
    FunctionsToExport = @(
        # Core Bridging
        'Get-SerenePalette',
        'Invoke-EXVS',
        'Start-EXVSWorker',
        'Stop-EXVSWorker',
        
        # Architecture (Phase 6 - EXVS 3.0)
        'Get-EXVSVersion',
        'Get-EXVSThemes',
        
        # Legacy Functions (Phase 1)
        'Write-SereneLog',
        'Write-SereneRule',
        'Write-SereneHeader',
        'Write-SereneBox',
        'Write-SereneList',
        'Write-SereneTable',
        'Write-SereneModelTable',
        'Write-SereneTree',
        'Write-SereneSyntax',
        'Write-SereneJson',
        'Write-SereneColumns',
        'Write-SereneTimeline',
        'Write-SereneBadge',
        'Write-SereneMarkdown',
        
        # Interactive Functions (Phase 2 - EXVS 3.0 / 4.0)
        'Read-SereneInput',
        'Read-SereneConfirm',
        'Read-SereneChoice',
        'Read-SereneMultiSelect',
        'Read-SereneFuzzySelect',
        'Invoke-SereneTask',
        
        # Diff & Review (Phase 3 - EXVS 3.0)
        'Write-SereneDiff',
        'Write-SereneCompare',
        
        # Live Rendering (Phase 4 - EXVS 3.0)
        'Write-SereneLive',
        'Write-SereneStream',
        'Write-SereneStatus',
        
        # Synergy Features (Phase 5 - EXVS 3.0)
        'Write-SereneWizard',
        'Write-SereneReview',
        
        # Analytics Functions
        'Write-SereneChart',
        'Write-SereneBreakdown',
        'Write-SereneDashboard',
        'Write-SereneSparkline',

        # Glyph System (Phase 3)
        'Get-EXGlyph',
        'Set-EXGlyphTheme',
        'Get-EXGlyphTheme',
        'Test-EXNerdFontSupport',

        # Animation (Phase 4)
        'Write-SereneSpinner',
        'Write-SereneProgress',

        # Themes (Phase 5)
        'Set-SerenePalette',
        'Get-SerenePaletteTheme',
        'Get-SerenePaletteList',

        # Export (Phase 6)
        'Export-EXVSScreenshot',
        'Test-EXVSHealth',
        'Show-SereneDemo',
        'Show-EXVSDemo',

        # Utility Helpers (Phase 7)
        'Write-SereneSpace',
        'ConvertTo-RichSafeText',

        # Prompt Theme Switcher (OMP)
        'Set-PoshTheme'
    )
    
    AliasesToExport   = @(
        'exvs'
    )
}
