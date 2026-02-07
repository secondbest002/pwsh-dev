@{
    RootModule        = 'EmptyX.Nexus.psm1'
    ModuleVersion     = '5.0.0'
    Author            = 'EmptyX Team'
    Description       = 'EmptyX Nexus - The Hybrid AI Core for PowerShell'
    
    FunctionsToExport = @(
        # === SESSION LIFECYCLE ===
        'Start-NexusSession',
        'Get-NexusSession',
        'Update-NexusSession',
        'Stop-NexusSession',
        
        # === TRACKING ===
        'Add-MCPUsage',
        'Add-ConfidenceScore',
        'Get-SessionStats',
        
        # === LESSON INTELLIGENCE ===
        'Update-LessonIndex',
        'Get-LessonList',
        'Find-Lesson',
        'Get-RelevantLessons',
        'Find-LessonByTag',
        
        # === QUALITY TRACKING ===
        'Add-TaskLog',
        'Test-QualityGates',
        'Get-SessionSummary',
        
        # === ADVANCED INTELLIGENCE ===
        'Search-LessonSemantic',
        'Get-ProjectContext',
        'Get-SessionAnalysis',
        'Get-LearningSuggestions',
        'New-NexusSkill',
        
        # === UTILITIES ===
        'Invoke-NexusCore',
        'Get-NexusVersion',
        'Test-NexusSession'
    )
    
    AliasesToExport   = @(
        'nexus',
        'session',
        'lesson',
        'quality',
        'context',
        'learn',
        'skill'
    )
}
