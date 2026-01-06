# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EventBus.ps1 :: Pub-Sub Event System for Cross-Module Communication         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# Script-scope event registry
$Script:EXEventHandlers = @{}
$Script:EXEventHistory = [System.Collections.Generic.List[PSCustomObject]]::new()

function Register-EXEvent {
    <#
    .SYNOPSIS
    Subscribe to an EmptyX event.
    .DESCRIPTION
    Register a handler (scriptblock) that will be invoked when the specified
    event is published. Multiple handlers can subscribe to the same event.
    .PARAMETER EventName
    Name of the event to subscribe to.
    .PARAMETER Handler
    ScriptBlock to execute when the event fires. Receives $EventData as parameter.
    .PARAMETER Id
    Optional unique identifier for this handler (for later removal).
    .EXAMPLE
    Register-EXEvent -EventName "ConfigChanged" -Handler { 
        param($Data) 
        Write-Host "Config key '$($Data.Key)' changed to '$($Data.Value)'" 
    }
    .EXAMPLE
    Register-EXEvent -EventName "ModuleLoaded" -Id "MyLogger" -Handler {
        param($Data)
        Write-EXLog -Message "Loaded: $($Data.Name)" -Level Debug -Source "EventBus"
    }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$EventName,

        [Parameter(Mandatory = $true, Position = 1)]
        [scriptblock]$Handler,

        [Parameter()]
        [string]$Id = [Guid]::NewGuid().ToString("N").Substring(0, 8)
    )

    if (-not $Script:EXEventHandlers.ContainsKey($EventName)) {
        $Script:EXEventHandlers[$EventName] = @{}
    }

    $Script:EXEventHandlers[$EventName][$Id] = @{
        Handler      = $Handler
        RegisteredAt = Get-Date
    }

    return [PSCustomObject]@{
        EventName = $EventName
        HandlerId = $Id
        Status    = "Registered"
    }
}

function Unregister-EXEvent {
    <#
    .SYNOPSIS
    Unsubscribe from an EmptyX event.
    .PARAMETER EventName
    Name of the event.
    .PARAMETER Id
    Handler ID to remove. If not specified, removes ALL handlers for the event.
    .EXAMPLE
    Unregister-EXEvent -EventName "ConfigChanged" -Id "MyHandler"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$EventName,

        [Parameter()]
        [string]$Id
    )

    if (-not $Script:EXEventHandlers.ContainsKey($EventName)) {
        return
    }

    if ($Id) {
        $Script:EXEventHandlers[$EventName].Remove($Id)
    }
    else {
        $Script:EXEventHandlers[$EventName] = @{}
    }
}

function Publish-EXEvent {
    <#
    .SYNOPSIS
    Fire an event to all registered subscribers.
    .DESCRIPTION
    Invokes all handlers registered for the specified event, passing the
    provided data to each handler. Handles errors gracefully to prevent
    one bad handler from breaking others.
    .PARAMETER EventName
    Name of the event to publish.
    .PARAMETER Data
    Data object to pass to handlers.
    .PARAMETER Async
    If set, runs handlers in background jobs (non-blocking).
    .EXAMPLE
    Publish-EXEvent -EventName "ConfigChanged" -Data @{ Key = "Theme"; Value = "Dark" }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$EventName,

        [Parameter(Position = 1)]
        [object]$Data,

        [Parameter()]
        [switch]$Async
    )

    # Record event in history (keep last 100)
    $EventRecord = [PSCustomObject]@{
        EventName = $EventName
        Data      = $Data
        Timestamp = Get-Date
        Handlers  = 0
    }

    if (-not $Script:EXEventHandlers.ContainsKey($EventName)) {
        $Script:EXEventHistory.Add($EventRecord)
        return
    }

    $Handlers = $Script:EXEventHandlers[$EventName]
    $EventRecord.Handlers = $Handlers.Count

    foreach ($Entry in $Handlers.GetEnumerator()) {
        $HandlerId = $Entry.Key
        $HandlerInfo = $Entry.Value

        try {
            if ($Async) {
                Start-Job -ScriptBlock $HandlerInfo.Handler -ArgumentList $Data | Out-Null
            }
            else {
                & $HandlerInfo.Handler $Data
            }
        }
        catch {
            # Log error but don't break other handlers
            if (Get-Command Write-EXLog -ErrorAction SilentlyContinue) {
                Write-EXLog -Message "Event handler '$HandlerId' failed: $_" -Level Warn -Source "EventBus"
            }
        }
    }

    $Script:EXEventHistory.Add($EventRecord)

    # Trim history to last 100 events
    while ($Script:EXEventHistory.Count -gt 100) {
        $Script:EXEventHistory.RemoveAt(0)
    }
}

function Get-EXEventSubscribers {
    <#
    .SYNOPSIS
    List all registered event handlers.
    .PARAMETER EventName
    Optional. Filter by event name.
    .EXAMPLE
    Get-EXEventSubscribers
    Get-EXEventSubscribers -EventName "ConfigChanged"
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$EventName
    )

    $Results = @()

    $Events = if ($EventName) {
        @{ $EventName = $Script:EXEventHandlers[$EventName] }
    }
    else {
        $Script:EXEventHandlers
    }

    foreach ($Event in $Events.GetEnumerator()) {
        if ($Event.Value) {
            foreach ($Handler in $Event.Value.GetEnumerator()) {
                $Results += [PSCustomObject]@{
                    EventName    = $Event.Key
                    HandlerId    = $Handler.Key
                    RegisteredAt = $Handler.Value.RegisteredAt
                }
            }
        }
    }

    return $Results
}

function Get-EXEventHistory {
    <#
    .SYNOPSIS
    View recent event history.
    .PARAMETER Last
    Number of recent events to show. Default: 20.
    .EXAMPLE
    Get-EXEventHistory -Last 10
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [int]$Last = 20
    )

    return $Script:EXEventHistory | Select-Object -Last $Last
}

# ─────────────────────────────────────────────────────────────────────────────
# BUILT-IN EVENT TYPES (Documentation)
# ─────────────────────────────────────────────────────────────────────────────
<#
Standard EmptyX Events:
- CoreInitialized   : Fired when EmptyX.Core finishes loading
- ModuleLoaded      : Fired when a module file is dot-sourced
- ConfigChanged     : Fired when Set-EXConfig modifies a value
- ErrorOccurred     : Fired when New-EXError creates an error object
#>
