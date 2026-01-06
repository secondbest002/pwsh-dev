@{
    # Module Identity
    RootModule        = 'EmptyX.Downloader.psm1'
    ModuleVersion     = '1.1.0'
    GUID              = 'a7b3c8d1-2e4f-5a6b-8c9d-0e1f2a3b4c5d'
    Author            = 'EmptyX'
    CompanyName       = 'EmptyX'
    Copyright         = '(c) 2026 EmptyX. All rights reserved.'
    Description       = 'Enterprise-grade specialist media downloader with intelligent history, smart sorting, and persistent configuration.'

    # Requirements
    PowerShellVersion = '7.0'
    # Optional dependencies (checked at runtime, not required)
    # RequiredModules   = @(
    #     'EmptyX.Core',
    #     'EmptyX.Theme'
    # )

    # Module Components - using wildcard to let Export-ModuleMember control
    FunctionsToExport = @(
        # YouTube
        'Get-YouTube',
        # Instagram
        'Get-Instagram',
        'Get-IGFollowings',
        'Get-IGHarvest',
        'Initialize-IGSession',
        'Sort-IGDownload',
        # TikTok
        'Get-TikTok',
        'Sort-TikTokDownload',
        # Config
        'Get-DLConfig',
        'Set-DLConfig',
        # History
        'Clear-DLHistory',
        'Get-DLHistory',
        'Remove-DLHistoryItem',
        # Engines
        'Get-DLEngine',
        'Get-DLEngines',
        # Queue
        'Add-DLQueueItem',
        'Clear-DLQueue',
        'Get-DLQueue',
        'Start-DLQueue',
        'Stop-DLQueue',
        # Resume
        'Clear-DLPartial',
        'Get-DLPartial',
        'Resume-DLDownload',
        # Safety
        'Get-SafetyStatus',
        'New-SafetyStrike',
        'Reset-SafetyStatus',
        # Visuals
        'Write-DLStatus',
        # Watcher
        'Add-DLSubscription',
        'Get-DLSubscription',
        'Invoke-DLWatch',
        'Remove-DLSubscription'
    )

    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @(
        'yt',         # Get-YouTube
        'ig',         # Get-Instagram
        'tt',         # Get-TikTok
        'ig-harvest', # Get-IGHarvest
        'igh',        # Get-IGHarvest
        'ig-login',   # Initialize-IGSession
        'dlh'         # Get-DLHistory
    )

    # Metadata
    PrivateData       = @{
        PSData = @{
            Tags         = @('Downloader', 'YouTube', 'Instagram', 'yt-dlp', 'gallery-dl', 'Media', 'EmptyX')
            LicenseUri   = ''
            ProjectUri   = ''
            ReleaseNotes = @'
v1.1.0 - Instagram Support
- Instagram bulk profile downloader via gallery-dl
- Smart input detection (URL or username)
- EXVS visual integration

v1.0.0 - Initial Release
- YouTube specialist with yt-dlp integration
- Download history with deduplication
- Smart sorting (ByDate, ByChannel, ByPlatform, ByFormat)
'@
        }
    }
}
