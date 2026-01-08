@{
    RootModule        = 'EmptyX.AgentSDK.psm1'
    ModuleVersion     = '4.0.0'
    Author            = 'EmptyX Team'
    Description       = 'Project SOUL - Session + Lessons + Quality + Advanced Intelligence'
    
    FunctionsToExport = @(
        # === SESSION LIFECYCLE ===
        'Start-AgentSession',
        'Get-AgentSession',
        'Update-AgentSession',
        'Stop-AgentSession',
        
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
        
        # === PHASE 5: ADVANCED INTELLIGENCE ===
        'Search-LessonSemantic',
        'Get-ProjectContext',
        'Get-SessionAnalysis',
        'Get-LearningSuggestions',
        
        # === UTILITIES ===
        'Invoke-AgentSDK',
        'Get-AgentSDKVersion',
        'Test-AgentSession'
    )
    
    AliasesToExport   = @(
        'soul',
        'session',
        'lesson',
        'quality',
        'context',
        'learn'
    )
}
