# =============================================================================
# EmptyX.AgentSDK - Project SOUL PowerShell Wrapper
# =============================================================================
# Provides PowerShell cmdlets for interacting with the AgentSDK Python backend.
# Session state management, MCP usage tracking, and confidence logging.
# =============================================================================

#region Configuration

$script:AgentSDKPath = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) ".agent\sdk\AgentSDK.py"

# Fallback path if module is installed elsewhere
if (-not (Test-Path $script:AgentSDKPath)) {
    $script:AgentSDKPath = Join-Path $env:USERPROFILE "Documents\PowerShell\.agent\sdk\AgentSDK.py"
}

#endregion

#region Core Utility

function Invoke-AgentSDK {
    <#
    .SYNOPSIS
        Invokes the AgentSDK Python backend with the specified command.
    
    .DESCRIPTION
        Low-level wrapper for calling AgentSDK.py CLI commands.
        Returns parsed JSON as PSCustomObject.
    
    .PARAMETER Command
        The SDK command to execute (e.g., 'session-start', 'get-stats').
    
    .PARAMETER Arguments
        Hashtable of additional arguments to pass to the command.
    
    .EXAMPLE
        Invoke-AgentSDK -Command 'session-start' -Arguments @{ model = 'gemini-flash' }
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        
        [hashtable]$Arguments = @{}
    )
    
    # Build argument list
    $argList = @($Command)
    
    foreach ($key in $Arguments.Keys) {
        $value = $Arguments[$key]
        $argName = "--$($key -replace '_', '-')"
        
        if ($null -ne $value -and $value -ne '') {
            $argList += $argName
            $argList += $value.ToString()
        }
    }
    
    try {
        # Execute Python SDK
        $result = & python $script:AgentSDKPath @argList 2>&1
        
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "AgentSDK returned exit code: $LASTEXITCODE"
        }
        
        # Parse JSON response
        $json = $result | Where-Object { $_ -is [string] } | Out-String
        return $json | ConvertFrom-Json
    }
    catch {
        Write-Warning "AgentSDK invocation failed: $_"
        return [PSCustomObject]@{
            success = $false
            error   = $_.Exception.Message
        }
    }
}

function Get-AgentSDKVersion {
    <#
    .SYNOPSIS
        Gets the AgentSDK version information.
    
    .EXAMPLE
        Get-AgentSDKVersion
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'version'
}

#endregion

#region Session Lifecycle

function Start-AgentSession {
    <#
    .SYNOPSIS
        Starts a new Agent session and initializes state tracking.
    
    .DESCRIPTION
        Creates a new session with the specified model and tier.
        Auto-detects model if not specified.
    
    .PARAMETER Model
        The AI model name (e.g., 'gemini-flash', 'claude-sonnet').
        If not specified, auto-detected from environment.
    
    .EXAMPLE
        Start-AgentSession -Model 'gemini-flash'
    
    .EXAMPLE
        # Auto-detect model
        Start-AgentSession
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$Model
    )
    
    $args = @{}
    if ($Model) { $args['model'] = $Model }
    
    $result = Invoke-AgentSDK -Command 'session-start' -Arguments $args
    
    if ($result.success) {
        Write-Verbose "Session started: $($result.session.session_id)"
    }
    
    return $result
}

function Get-AgentSession {
    <#
    .SYNOPSIS
        Gets the current session state or a specific session.
    
    .PARAMETER SessionId
        Optional specific session ID to retrieve.
    
    .EXAMPLE
        Get-AgentSession
    
    .EXAMPLE
        Get-AgentSession -SessionId '20260108-001'
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$SessionId
    )
    
    $args = @{}
    if ($SessionId) { $args['session_id'] = $SessionId }
    
    return Invoke-AgentSDK -Command 'session-get' -Arguments $args
}

function Test-AgentSession {
    <#
    .SYNOPSIS
        Tests if there is an active Agent session.
    
    .EXAMPLE
        if (Test-AgentSession) { "Session active" }
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    
    $result = Get-AgentSession
    return $result.success -and $result.session.status -eq 'active'
}

function Update-AgentSession {
    <#
    .SYNOPSIS
        Updates the current session with new values.
    
    .PARAMETER Model
        Update the model name.
    
    .PARAMETER Tier
        Update the strictness tier.
    
    .PARAMETER Notes
        Add notes to the session.
    
    .PARAMETER TaskCount
        Update the task count.
    
    .EXAMPLE
        Update-AgentSession -Notes 'Completed Phase 1'
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$Model,
        [string]$Tier,
        [string]$Notes,
        [int]$TaskCount
    )
    
    $args = @{}
    if ($Model) { $args['model'] = $Model }
    if ($Tier) { $args['tier'] = $Tier }
    if ($Notes) { $args['notes'] = $Notes }
    if ($TaskCount -gt 0) { $args['task_count'] = $TaskCount }
    
    return Invoke-AgentSDK -Command 'session-update' -Arguments $args
}

function Stop-AgentSession {
    <#
    .SYNOPSIS
        Ends the current session and finalizes state.
    
    .EXAMPLE
        Stop-AgentSession
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    $result = Invoke-AgentSDK -Command 'session-end'
    
    if ($result.success) {
        Write-Verbose "Session ended: $($result.session.session_id)"
    }
    
    return $result
}

#endregion

#region Tracking

function Add-MCPUsage {
    <#
    .SYNOPSIS
        Logs MCP tool usage to the current session.
    
    .DESCRIPTION
        Records when MCP tools (sequential-thinking, perplexity-ask, etc.) are used.
        Tracks thoughts count, queries, and duration.
    
    .PARAMETER Tool
        The MCP tool name (e.g., 'sequential-thinking', 'perplexity-ask').
    
    .PARAMETER Thoughts
        Number of thoughts (for sequential-thinking).
    
    .PARAMETER Query
        Query text (for perplexity-ask).
    
    .PARAMETER DurationMs
        Duration in milliseconds.
    
    .EXAMPLE
        Add-MCPUsage -Tool 'sequential-thinking' -Thoughts 8
    
    .EXAMPLE
        Add-MCPUsage -Tool 'perplexity-ask' -Query 'PowerShell best practices'
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Tool,
        
        [int]$Thoughts,
        
        [string]$Query,
        
        [int]$DurationMs
    )
    
    $args = @{ tool = $Tool }
    if ($Thoughts -gt 0) { $args['thoughts'] = $Thoughts }
    if ($Query) { $args['query'] = $Query }
    if ($DurationMs -gt 0) { $args['duration_ms'] = $DurationMs }
    
    return Invoke-AgentSDK -Command 'mcp-log' -Arguments $args
}

function Add-ConfidenceScore {
    <#
    .SYNOPSIS
        Logs a confidence score to the current session.
    
    .PARAMETER Score
        Confidence score (0-100).
    
    .PARAMETER Justification
        Reason for the confidence level.
    
    .EXAMPLE
        Add-ConfidenceScore -Score 85 -Justification 'Verified via official docs'
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(0, 100)]
        [double]$Score,
        
        [string]$Justification = ''
    )
    
    $args = @{
        score         = $Score
        justification = $Justification
    }
    
    return Invoke-AgentSDK -Command 'confidence-log' -Arguments $args
}

function Get-SessionStats {
    <#
    .SYNOPSIS
        Gets statistics for the current session.
    
    .DESCRIPTION
        Returns MCP usage counts, total thoughts, confidence metrics, etc.
    
    .EXAMPLE
        Get-SessionStats
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'get-stats'
}

#endregion

#region Lesson Intelligence

function Update-LessonIndex {
    <#
    .SYNOPSIS
        Rebuilds the lesson index from .agent/lessons.
    
    .DESCRIPTION
        Scans all lesson files, parses YAML frontmatter, and builds a cached index.
    
    .EXAMPLE
        Update-LessonIndex
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'lesson-index'
}

function Get-LessonList {
    <#
    .SYNOPSIS
        Lists all indexed lessons.
    
    .EXAMPLE
        Get-LessonList
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'lesson-list'
}

function Find-Lesson {
    <#
    .SYNOPSIS
        Searches lessons by keyword.
    
    .PARAMETER Query
        Search query (keywords).
    
    .PARAMETER Limit
        Maximum results (default: 5).
    
    .EXAMPLE
        Find-Lesson -Query "scope"
    
    .EXAMPLE
        Find-Lesson -Query "Write-Host" -Limit 3
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [int]$Limit = 5
    )
    
    return Invoke-AgentSDK -Command 'lesson-search' -Arguments @{
        query = $Query
        limit = $Limit
    }
}

function Get-RelevantLessons {
    <#
    .SYNOPSIS
        Finds lessons most relevant to a task or context.
    
    .DESCRIPTION
        Uses keyword matching and heuristics to find the most relevant lessons
        for a given task description or context.
    
    .PARAMETER Query
        Task or context description.
    
    .PARAMETER Limit
        Maximum lessons to return (default: 3).
    
    .EXAMPLE
        Get-RelevantLessons -Query "module loading issue"
    
    .EXAMPLE
        Get-RelevantLessons -Query "Write-Host in tests" -Limit 5
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [int]$Limit = 3
    )
    
    return Invoke-AgentSDK -Command 'lesson-relevant' -Arguments @{
        query = $Query
        limit = $Limit
    }
}

function Find-LessonByTag {
    <#
    .SYNOPSIS
        Searches lessons by tags.
    
    .PARAMETER Tags
        Array of tags to search for.
    
    .PARAMETER Limit
        Maximum results (default: 10).
    
    .EXAMPLE
        Find-LessonByTag -Tags @('powershell', 'module-design')
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string[]]$Tags,
        
        [int]$Limit = 10
    )
    
    $tagsString = $Tags -join ','
    
    return Invoke-AgentSDK -Command 'lesson-tags' -Arguments @{
        tags  = $tagsString
        limit = $Limit
    }
}

#endregion

#region Quality Tracking

function Add-TaskLog {
    <#
    .SYNOPSIS
        Logs task completion to the current session.
    
    .PARAMETER Name
        Task name or description.
    
    .PARAMETER Complexity
        Task complexity (1-10).
    
    .PARAMETER DurationMin
        Duration in minutes.
    
    .EXAMPLE
        Add-TaskLog -Name "Implement Feature X" -Complexity 7 -DurationMin 45
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        
        [ValidateRange(1, 10)]
        [int]$Complexity = 5,
        
        [double]$DurationMin = 0
    )
    
    return Invoke-AgentSDK -Command 'task-log' -Arguments @{
        name       = $Name
        complexity = $Complexity
        duration   = $DurationMin
    }
}

function Test-QualityGates {
    <#
    .SYNOPSIS
        Checks quality gate compliance for current session.
    
    .DESCRIPTION
        Evaluates thought depth, research verification, and confidence logging
        against tier-specific thresholds.
    
    .EXAMPLE
        Test-QualityGates
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'quality-check'
}

function Get-SessionSummary {
    <#
    .SYNOPSIS
        Gets a comprehensive summary of the current session.
    
    .DESCRIPTION
        Returns session metrics, MCP usage breakdown, and quality gate status.
    
    .EXAMPLE
        Get-SessionSummary
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'session-summary'
}

#endregion

#region Phase 5: Advanced Intelligence

function Search-LessonSemantic {
    <#
    .SYNOPSIS
        Semantic search for lessons using TF-IDF similarity.
    
    .DESCRIPTION
        Searches lessons based on intent/meaning rather than exact keywords.
        Understands that "module loading issue" relates to "scoping".
    
    .PARAMETER Query
        Search query (natural language).
    
    .PARAMETER Limit
        Maximum results (default: 5).
    
    .EXAMPLE
        Search-LessonSemantic -Query "module loading issue"
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Query,
        
        [int]$Limit = 5
    )
    
    return Invoke-AgentSDK -Command 'semantic-search' -Arguments @{
        query = $Query
        limit = $Limit
    }
}

function Get-ProjectContext {
    <#
    .SYNOPSIS
        Gets proactive context for a module or task.
    
    .DESCRIPTION
        Automatically gathers relevant information based on the query:
        - Related lessons
        - Recent session notes
        - Suggested workflows
        - Quality requirements
    
    .PARAMETER Query
        Module name (e.g., "EmptyX.Downloader") or task description.
    
    .EXAMPLE
        Get-ProjectContext -Query "EmptyX.Downloader"
    
    .EXAMPLE
        Get-ProjectContext -Query "fix bug in authentication"
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [string]$Query
    )
    
    return Invoke-AgentSDK -Command 'get-context' -Arguments @{
        query = $Query
    }
}

function Get-SessionAnalysis {
    <#
    .SYNOPSIS
        Analyzes current session for patterns and insights.
    
    .DESCRIPTION
        Examines MCP usage, notes, and activity to detect patterns
        that could be useful for learning.
    
    .EXAMPLE
        Get-SessionAnalysis
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'analyze-session'
}

function Get-LearningSuggestions {
    <#
    .SYNOPSIS
        Gets auto-learning suggestions based on session activity.
    
    .DESCRIPTION
        Analyzes the current session and suggests potential lessons
        that could be created from the work done.
    
    .EXAMPLE
        Get-LearningSuggestions
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()
    
    return Invoke-AgentSDK -Command 'suggest-lessons'
}

#endregion

#region Aliases

Set-Alias -Name 'soul' -Value 'Invoke-AgentSDK'
Set-Alias -Name 'session' -Value 'Get-AgentSession'
Set-Alias -Name 'lesson' -Value 'Find-Lesson'
Set-Alias -Name 'quality' -Value 'Test-QualityGates'
Set-Alias -Name 'context' -Value 'Get-ProjectContext'
Set-Alias -Name 'learn' -Value 'Get-LearningSuggestions'

#endregion

# Export module members
Export-ModuleMember -Function @(
    # Session
    'Invoke-AgentSDK',
    'Get-AgentSDKVersion',
    'Start-AgentSession',
    'Get-AgentSession',
    'Test-AgentSession',
    'Update-AgentSession',
    'Stop-AgentSession',
    'Add-MCPUsage',
    'Add-ConfidenceScore',
    'Get-SessionStats',
    # Lessons
    'Update-LessonIndex',
    'Get-LessonList',
    'Find-Lesson',
    'Get-RelevantLessons',
    'Find-LessonByTag',
    # Quality
    'Add-TaskLog',
    'Test-QualityGates',
    'Get-SessionSummary',
    # Phase 5: Advanced Intelligence
    'Search-LessonSemantic',
    'Get-ProjectContext',
    'Get-SessionAnalysis',
    'Get-LearningSuggestions'
) -Alias @('soul', 'session', 'lesson', 'quality', 'context', 'learn')
