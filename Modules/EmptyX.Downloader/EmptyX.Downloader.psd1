@{
    # Module Identity
    RootModule        = 'EmptyX.Downloader.psm1'
    ModuleVersion     = '2.1.0'
    GUID              = 'a7b3c8d1-2e4f-5a6b-8c9d-0e1f2a3b4c5d'
    Author            = 'EmptyX'
    CompanyName       = 'EmptyX'
    Copyright         = '(c) 2026 EmptyX. All rights reserved.'
    Description       = 'Specialist Media Archival & Acquisition System (Instagram, MissAV, LeakGallery) with session management, deduplication, and batch archiving.'

    # Requirements
    PowerShellVersion = '7.0'

    # Module Components
    FunctionsToExport = @(
        # Instagram Specialist Archival
        'Get-Instagram',
        'Get-InstagramClipboard',
        'Sync-Instagram',
        'Manage-IGWatchlist',
        'Start-IGTUI',
        'Set-IGAuth',
        'Get-IGAuth',
        'Test-IGAuth',
        'Get-IGHarvest',
        'Get-IGFollowings',
        'Move-IGDownload',
        # Maintenance & Tooling
        'Update-DLTools',
        'Test-DLHealth',
        'Start-DLHub',
        'Sync-DLAll',
        'Send-DLNotification',
        'Register-DLNotificationListener',
        # MissAV Specialist Acquisition & Discovery
        'Get-MissAV',
        'Start-MissAV',
        'Find-MissAV',
        'Get-MissAVClipboard',
        'Manage-MissAVWatchlist',
        'Sync-MissAV',
        # LeakGallery Specialist Acquisition
        'Get-LeakGallery',
        'Manage-LGWatchlist',
        'Sync-LeakGallery',
        'Find-LeakGallery',
        'Get-LeakGalleryClipboard',
        'Start-LeakGalleryTUI',
        # Config & Settings
        'Get-DLConfig',
        'Set-DLConfig',
        'Get-DLPreset',
        'Set-DLPreset',
        'Invoke-DLBatch',
        # History & Deduplication
        'Clear-DLHistory',
        'Get-DLHistory',
        'Get-DLStats',
        'Remove-DLHistoryItem',
        # Engine Registry & Safety
        'Get-DLEngine',
        'Get-DLEngines',
        'Invoke-DLEngine',
        'Get-DLErrorGuidance',
        'Get-DLPartial',
        'Clear-DLPartial',
        'Resume-DLDownload',
        'Join-MediaSegments',
        'Get-SafetyStatus',
        'New-SafetyStrike',
        'Reset-SafetyStatus',
        'Get-SafetyQuota',
        'Add-SafetyQuotaUsage',
        'Get-IGJitterDelay'
    )

    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @(
        'ig',            # Get-Instagram
        'ig-archive',    # Get-Instagram
        'ig-clip',       # Get-InstagramClipboard
        'ig-sync',       # Sync-Instagram
        'ig-watch',      # Manage-IGWatchlist
        'ig-tui',        # Start-IGTUI
        'ig-auth',       # Set-IGAuth
        'ig-login',      # Set-IGAuth
        'ig-status',     # Get-IGAuth
        'ig-check',      # Test-IGAuth
        'ig-harvest',    # Get-IGHarvest
        'igh',           # Get-IGHarvest
        'Sort-IGDownload', # Move-IGDownload
        'dl-update',     # Update-DLTools
        'dl-doctor',     # Test-DLHealth
        'dl-hub',        # Start-DLHub
        'dl-sync',       # Sync-DLAll
        'dl-stats',      # Get-DLStats
        'dlh',           # Get-DLHistory
        'dl-preset',     # Get-DLPreset
        'dl',            # Invoke-DLBatch
        'missav',        # Get-MissAV
        'missav-tui',    # Start-MissAV
        'missav-search', # Find-MissAV
        'missav-clip',   # Get-MissAVClipboard
        'missav-watch',  # Manage-MissAVWatchlist
        'missav-sync',   # Sync-MissAV
        'leakgallery',   # Get-LeakGallery
        'lg',            # Get-LeakGallery
        'lg-watch',      # Manage-LGWatchlist
        'lg-sync',       # Sync-LeakGallery
        'lg-search',     # Find-LeakGallery
        'lg-clip',       # Get-LeakGalleryClipboard
        'lg-tui'         # Start-LeakGalleryTUI
    )

    # Metadata
    PrivateData       = @{
        PSData = @{
            Tags         = @('Downloader', 'Instagram', 'MissAV', 'LeakGallery', 'Archival', 'gallery-dl', 'Media', 'EmptyX')
            LicenseUri   = ''
            ProjectUri   = ''
            ReleaseNotes = @'
v2.1.0 - Multi-Specialist Media Archiver (Instagram, MissAV, LeakGallery)
- Dedicated Instagram profile, post, reel, story, and highlight archiving
- MissAV HLS acquisition engine + Rich TUI browser & search
- LeakGallery profile/media acquisition engine
- Browser cookie auto-discovery (Chrome, Edge, Firefox, Brave, Opera)
- Permanent SQLite deduplication archive to avoid redownloading media
- Completely removed legacy YouTube and TikTok downloaders
'@
        }
    }
}
