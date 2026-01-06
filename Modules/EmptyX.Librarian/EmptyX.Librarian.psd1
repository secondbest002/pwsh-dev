@{
    RootModule        = 'EmptyX.Librarian.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author            = 'Firda'
    CompanyName       = 'EmptyX'
    Description       = 'The Universal Knowledge Keeper - AI-powered documentation reader and chat assistant.'
    PowerShellVersion = '7.0'
    
    RequiredModules   = @('EmptyX.Theme')
    
    FunctionsToExport = @(
        # Core Knowledge
        'Update-Library',
        'Get-LibraryIndex',
        'Find-LibraryItem',
        
        # AI Interface
        'Ask-Librarian',
        'Enter-LibrarianChat',
        'Enter-LibrarianTUI',    # [NEW] CLI Bridge
        'Invoke-LibrarianThink',
        
        # Configuration
        'Get-LibrarianStatus',
        'Set-LibrarianConfig',
        'Get-LibrarianConfig',
        'Set-LibrarianAPIKey',
        'Get-LibrarianAPIKey'
    )
    
    AliasesToExport   = @(
        'lib',
        'ask-lib',
        'libchat',
        'libthink',
        'libtui'
    )
    
    PrivateData       = @{
        PSData = @{
            Tags       = @('AI', 'Documentation', 'Librarian', 'Knowledge', 'Gemini', 'EmptyX')
            ProjectUri = 'https://github.com/firda/emptyx-librarian'
        }
    }
}
