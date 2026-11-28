# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Safety.ps1 :: Account Safety & Ban Management                               ║
# ║  Tracks bans/limits per platform and enforces cooldown periods               ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Get-SafetyPath {
    return [System.IO.Path]::Combine($env:APPDATA, "EmptyX", "Downloader", "safety.json")
}

function Save-SafetyState {
    param($State)
    $Path = Get-SafetyPath
    $Dir = Split-Path $Path -Parent
    if (-not (Test-Path $Dir)) { New-Item $Dir -ItemType Directory -Force | Out-Null }
    if ($State -is [hashtable] -and $State.ContainsKey("Instagram")) {
        $State["SchemaVersion"] = 2
    }
    $State | ConvertTo-Json -Depth 8 | Set-Content $Path -Encoding UTF8
}

function ConvertTo-SafetyHashtable {
    param($InputObject)
    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $Result = @{}
        $InputObject.PSObject.Properties | ForEach-Object {
            $Result[$_.Name] = ConvertTo-SafetyHashtable -InputObject $_.Value
        }
        return $Result
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $Result = @{}
        foreach ($K in $InputObject.Keys) {
            $Result[$K] = ConvertTo-SafetyHashtable -InputObject $InputObject[$K]
        }
        return $Result
    }
    if (($InputObject -is [System.Collections.IEnumerable]) -and -not ($InputObject -is [string])) {
        $Items = @()
        foreach ($Elem in $InputObject) {
            $Items += ,(ConvertTo-SafetyHashtable -InputObject $Elem)
        }
        return $Items
    }
    return $InputObject
}

function Get-SafetyDailyLimit {
    if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) {
        $Configured = Get-DLConfig -Key "InstagramDailyItemLimit"
        if ($null -ne $Configured -and [int]$Configured -gt 0) {
            return [int]$Configured
        }
    }
    return 500
}

function Initialize-InstagramSessionState {
    param(
        [hashtable]$State,
        [string]$SessionKey = "default"
    )
    $EffectiveKey = if ([string]::IsNullOrWhiteSpace($SessionKey)) { "default" } else { $SessionKey }
    $State["SchemaVersion"] = 2
    if (-not $State.ContainsKey("Instagram") -or -not ($State["Instagram"] -is [hashtable])) {
        $State["Instagram"] = @{}
    }
    if (-not $State["Instagram"].ContainsKey("Sessions") -or -not ($State["Instagram"]["Sessions"] -is [hashtable])) {
        $State["Instagram"]["Sessions"] = @{}
    }
    $Sessions = $State["Instagram"]["Sessions"]
    if (-not $Sessions.ContainsKey($EffectiveKey) -or -not ($Sessions[$EffectiveKey] -is [hashtable])) {
        $TodayUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd")
        $Sessions[$EffectiveKey] = @{
            Status        = "Clean"
            Reason        = $null
            BlockedUntil  = $null
            LastStrike    = $null
            StrikeHistory = @()
            DailyQuota    = @{
                Date       = $TodayUtc
                Downloaded = 0
                Limit      = (Get-SafetyDailyLimit)
            }
        }
    }
    return $Sessions[$EffectiveKey]
}

function Restore-SafetyState {
    $Path = Get-SafetyPath
    if (Test-Path $Path) {
        try {
            $JsonObject = Get-Content $Path -Raw | ConvertFrom-Json
            $Hash = ConvertTo-SafetyHashtable -InputObject $JsonObject
            if (-not ($Hash -is [hashtable])) {
                return @{}
            }
            if ($Hash.ContainsKey("Instagram") -and ($Hash["Instagram"] -is [hashtable])) {
                $IgState = $Hash["Instagram"]
                $HasLegacyKeys = $IgState.ContainsKey("Status") -or $IgState.ContainsKey("BlockedUntil") -or $IgState.ContainsKey("Reason") -or $IgState.ContainsKey("LastStrike")
                if ($HasLegacyKeys -and -not $IgState.ContainsKey("Sessions")) {
                    $LegacyEntry = @{
                        Status        = if ($IgState.ContainsKey("Status")) { $IgState["Status"] } else { "Clean" }
                        Reason        = if ($IgState.ContainsKey("Reason")) { $IgState["Reason"] } else { $null }
                        BlockedUntil  = if ($IgState.ContainsKey("BlockedUntil")) { $IgState["BlockedUntil"] } else { $null }
                        LastStrike    = if ($IgState.ContainsKey("LastStrike")) { $IgState["LastStrike"] } else { $null }
                        StrikeHistory = @()
                        DailyQuota    = @{
                            Date       = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd")
                            Downloaded = 0
                            Limit      = (Get-SafetyDailyLimit)
                        }
                    }
                    $Hash["SchemaVersion"] = 2
                    $Hash["Instagram"] = @{
                        Sessions = @{
                            default = $LegacyEntry
                        }
                    }
                }
            }
            return $Hash
        }
        catch { return @{} }
    }
    return @{}
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────

function Get-SafetyStatus {
    <#
    .SYNOPSIS
        Gets the current safety status for a platform (and optional Instagram session).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [string]$SessionKey = "default"
    )

    $State = Restore-SafetyState
    if (-not $State.ContainsKey($Platform)) {
        return @{
            IsBlocked = $false
            Status    = "Clean"
        }
    }

    if ($Platform -eq "Instagram") {
        $EffectiveKey = if ([string]::IsNullOrWhiteSpace($SessionKey)) { "default" } else { $SessionKey }
        $IgState = $State["Instagram"]
        if (-not ($IgState -is [hashtable]) -or -not $IgState.ContainsKey("Sessions") -or -not ($IgState["Sessions"] -is [hashtable])) {
            return @{
                IsBlocked = $false
                Status    = "Clean"
            }
        }
        $Sessions = $IgState["Sessions"]
        if (-not $Sessions.ContainsKey($EffectiveKey)) {
            return @{
                IsBlocked = $false
                Status    = "Clean"
            }
        }
        $SessionState = $Sessions[$EffectiveKey]
        if (-not $SessionState.BlockedUntil) {
            return @{
                IsBlocked = $false
                Status    = "Clean"
            }
        }

        $BlockedUntil = ([datetime]$SessionState.BlockedUntil).ToUniversalTime()
        $NowUtc = (Get-Date).ToUniversalTime()

        if ($NowUtc -ge $BlockedUntil) {
            $SessionState["Status"] = "Clean"
            $SessionState["Reason"] = $null
            $SessionState["BlockedUntil"] = $null
            Save-SafetyState $State
            return @{
                IsBlocked   = $false
                Status      = "Clean"
                LastCleaned = $NowUtc
            }
        }

        return @{
            IsBlocked         = $true
            Status            = $SessionState.Status
            BlockedUntil      = $BlockedUntil
            EstimatedRecovery = New-TimeSpan -Start $NowUtc -End $BlockedUntil
            Reason            = $SessionState.Reason
        }
    }

    $PlatformState = $State[$Platform]
    if (-not $PlatformState.BlockedUntil) {
        return @{
            IsBlocked = $false
            Status    = "Clean"
        }
    }

    $BlockedUntil = [datetime]$PlatformState.BlockedUntil
    $Now = Get-Date

    if ($Now -ge $BlockedUntil) {
        # Expired - Clean it up
        $State.Remove($Platform)
        Save-SafetyState $State
        return @{
            IsBlocked   = $false
            Status      = "Clean"
            LastCleaned = $Now
        }
    }

    return @{
        IsBlocked         = $true
        Status            = $PlatformState.Status
        BlockedUntil      = $BlockedUntil
        EstimatedRecovery = New-TimeSpan -Start $Now -End $BlockedUntil
        Reason            = $PlatformState.Reason
    }
}

function New-SafetyStrike {
    <#
    .SYNOPSIS
        Records a safety strike (ban event) with rolling 24h escalation for Instagram.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [Parameter(Mandatory)]
        [ValidateSet("SoftBan", "HardBan", "VelocityLimit")]
        [string]$Type,

        [string]$Reason = "Automated detection",

        [string]$SessionKey = "default"
    )

    $State = Restore-SafetyState

    if ($Platform -eq "Instagram") {
        $SessionState = Initialize-InstagramSessionState -State $State -SessionKey $SessionKey
        $NowUtc = (Get-Date).ToUniversalTime()
        $CutoffUtc = $NowUtc.AddHours(-24)

        $PrunedHistory = [System.Collections.Generic.List[hashtable]]::new()
        if ($null -ne $SessionState["StrikeHistory"]) {
            foreach ($Entry in @($SessionState["StrikeHistory"])) {
                if ($null -ne $Entry -and $Entry.Timestamp) {
                    try {
                        $EntryTime = ([datetime]$Entry.Timestamp).ToUniversalTime()
                        if ($EntryTime -gt $CutoffUtc) {
                            $PrunedHistory.Add(@{
                                    Type      = [string]$Entry.Type
                                    Timestamp = $EntryTime.ToString("o")
                                    Reason    = [string]$Entry.Reason
                                })
                        }
                    }
                    catch {
                        Write-Verbose "[Safety] Ignoring malformed strike timestamp."
                    }
                }
            }
        }

        $PrunedHistory.Add(@{
                Type      = $Type
                Timestamp = $NowUtc.ToString("o")
                Reason    = $Reason
            })

        $VelocityCount = @($PrunedHistory | Where-Object { $_.Type -eq "VelocityLimit" }).Count
        $EffectiveType = $Type
        $EffectiveReason = $Reason
        if ($Type -eq "VelocityLimit" -and $VelocityCount -ge 3) {
            $EffectiveType = "SoftBan"
            $EffectiveReason = "[Auto-Escalated 3x VelocityLimit/24h] $Reason"
        }

        $Duration = switch ($EffectiveType) {
            "VelocityLimit" { New-TimeSpan -Hours 1 }
            "SoftBan" { New-TimeSpan -Hours 24 }
            "HardBan" { New-TimeSpan -Days 7 }
        }
        $BlockedUntil = $NowUtc.Add($Duration)

        $SessionState["Status"] = $EffectiveType
        $SessionState["Reason"] = $EffectiveReason
        $SessionState["BlockedUntil"] = $BlockedUntil.ToString("o")
        $SessionState["LastStrike"] = $NowUtc.ToString("o")
        $SessionState["StrikeHistory"] = @($PrunedHistory.ToArray())

        if ($PSCmdlet.ShouldProcess("SafetyState", "Record Strike: $Platform ($SessionKey) / $EffectiveType")) {
            Save-SafetyState $State
        }

        Write-SereneLog -Message "SAFETY STRIKE RECORDED [$Platform :: $SessionKey]" -Style Warning
        Write-SereneLog -Message "   Type: $EffectiveType" -Style Warning
        Write-SereneLog -Message "   Blocked Until: $BlockedUntil" -Style Warning
        return
    }

    $Now = Get-Date

    # Calculate Cooldown
    $Duration = switch ($Type) {
        "VelocityLimit" { New-TimeSpan -Hours 1 }
        "SoftBan" { New-TimeSpan -Hours 24 }
        "HardBan" { New-TimeSpan -Days 7 }
    }

    $BlockedUntil = $Now.Add($Duration)

    $State[$Platform] = @{
        Status       = $Type
        Reason       = $Reason
        BlockedUntil = $BlockedUntil.ToString("o")
        LastStrike   = $Now.ToString("o")
    }

    if ($PSCmdlet.ShouldProcess("SafetyState", "Record Strike: $Platform / $Type")) {
        Save-SafetyState $State
    }

    Write-SereneLog -Message "SAFETY STRIKE RECORDED [$Platform]" -Style Warning
    Write-SereneLog -Message "   Type: $Type" -Style Warning
    Write-SereneLog -Message "   Blocked Until: $BlockedUntil" -Style Warning
}

function Reset-SafetyStatus {
    <#
    .SYNOPSIS
        Manually clears safety status (Override).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform,

        [string]$SessionKey
    )

    $State = Restore-SafetyState
    if (-not $State.ContainsKey($Platform)) {
        return
    }

    if ($Platform -eq "Instagram" -and $PSBoundParameters.ContainsKey('SessionKey') -and -not [string]::IsNullOrWhiteSpace($SessionKey)) {
        $IgState = $State["Instagram"]
        if (($IgState -is [hashtable]) -and $IgState.ContainsKey("Sessions") -and ($IgState["Sessions"] -is [hashtable]) -and $IgState["Sessions"].ContainsKey($SessionKey)) {
            $IgState["Sessions"].Remove($SessionKey)
            if ($PSCmdlet.ShouldProcess("SafetyState", "Reset Status: $Platform ($SessionKey)")) {
                Save-SafetyState $State
                Write-Verbose "Safety status reset for $Platform ($SessionKey)"
            }
        }
        return
    }

    $State.Remove($Platform)
    if ($PSCmdlet.ShouldProcess("SafetyState", "Reset Status: $Platform")) {
        Save-SafetyState $State
        Write-Verbose "Safety status reset for $Platform"
    }
}

function Get-SafetyQuota {
    <#
    .SYNOPSIS
        Returns the daily UTC download quota status for a platform session.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform = "Instagram",

        [string]$SessionKey = "default"
    )

    $NowUtc = (Get-Date).ToUniversalTime()
    $TodayUtc = $NowUtc.ToString("yyyy-MM-dd")
    $ResetAtUtc = $NowUtc.Date.AddDays(1).ToString("yyyy-MM-ddTHH:mm:ssZ")
    $Limit = Get-SafetyDailyLimit

    $State = Restore-SafetyState
    $EffectiveKey = if ([string]::IsNullOrWhiteSpace($SessionKey)) { "default" } else { $SessionKey }

    $Downloaded = 0
    $NeedsPersist = $false

    if ($Platform -eq "Instagram" -and $State.ContainsKey("Instagram") -and ($State["Instagram"] -is [hashtable]) -and $State["Instagram"].ContainsKey("Sessions")) {
        $Sessions = $State["Instagram"]["Sessions"]
        if (($Sessions -is [hashtable]) -and $Sessions.ContainsKey($EffectiveKey)) {
            $SessionEntry = $Sessions[$EffectiveKey]
            $Dq = $SessionEntry["DailyQuota"]
            if ($Dq -is [hashtable]) {
                if ($Dq["Date"] -eq $TodayUtc) {
                    $Downloaded = [int]$Dq["Downloaded"]
                }
                else {
                    $SessionEntry["DailyQuota"] = @{
                        Date       = $TodayUtc
                        Downloaded = 0
                        Limit      = $Limit
                    }
                    $NeedsPersist = $true
                }
            }
        }
    }

    if ($NeedsPersist) {
        Save-SafetyState $State
    }

    $Remaining = [Math]::Max(0, $Limit - $Downloaded)
    return @{
        Date        = $TodayUtc
        Downloaded  = $Downloaded
        Limit       = $Limit
        Remaining   = $Remaining
        IsExhausted = ($Downloaded -ge $Limit)
        ResetAtUtc  = $ResetAtUtc
    }
}

function Add-SafetyQuotaUsage {
    <#
    .SYNOPSIS
        Increments the daily UTC download counter for a platform session.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform = "Instagram",

        [string]$SessionKey = "default",

        [Parameter(Mandatory)]
        [int]$Count
    )

    if ($Count -le 0) {
        return
    }

    $Current = Get-SafetyQuota -Platform $Platform -SessionKey $SessionKey
    $State = Restore-SafetyState
    if ($Platform -eq "Instagram") {
        $SessionState = Initialize-InstagramSessionState -State $State -SessionKey $SessionKey
        $SessionState["DailyQuota"] = @{
            Date       = $Current.Date
            Downloaded = [Math]::Min([int]$Current.Limit, ([int]$Current.Downloaded + $Count))
            Limit      = [int]$Current.Limit
        }
        Save-SafetyState $State
    }
}

function Get-IGJitterDelay {
    <#
    .SYNOPSIS
        Returns a bounded randomized inter-account delay in seconds.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [double]$MinSeconds = 15.0,
        [double]$MaxSeconds = 45.0
    )

    if ($MaxSeconds -le $MinSeconds) {
        return [Math]::Round($MinSeconds, 2)
    }

    $Raw = Get-Random -Minimum $MinSeconds -Maximum $MaxSeconds
    return [Math]::Round([double]$Raw, 2)
}
