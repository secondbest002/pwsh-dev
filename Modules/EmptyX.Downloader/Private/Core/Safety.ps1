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
    $State | ConvertTo-Json -Depth 5 | Set-Content $Path -Encoding UTF8
}

function Restore-SafetyState {
    $Path = Get-SafetyPath
    if (Test-Path $Path) {
        try {
            $JsonObject = Get-Content $Path -Raw | ConvertFrom-Json
            # Convert PSCustomObject to Hashtable (PS 5.1 compatibility)
            # -AsHashtable is PS 7+ only, so we do it manually
            $Hash = @{}
            if ($null -ne $JsonObject) {
                $JsonObject.PSObject.Properties | ForEach-Object {
                    # Each platform entry is also PSCustomObject, convert it too
                    if ($_.Value -is [System.Management.Automation.PSCustomObject]) {
                        $InnerHash = @{}
                        $_.Value.PSObject.Properties | ForEach-Object {
                            $InnerHash[$_.Name] = $_.Value
                        }
                        $Hash[$_.Name] = $InnerHash
                    }
                    else {
                        $Hash[$_.Name] = $_.Value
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
        Gets the current safety status for a platform.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateSet("Instagram", "MissAV", "LeakGallery")]
        [string]$Platform
    )

    $State = Restore-SafetyState
    if (-not $State.ContainsKey($Platform)) {
        return @{
            IsBlocked = $false
            Status    = "Clean"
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
        Records a safety strike (ban event).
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

        [string]$Reason = "Automated detection"
    )

    $State = Restore-SafetyState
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
        [string]$Platform
    )

    $State = Restore-SafetyState
    if ($State.ContainsKey($Platform)) {
        $State.Remove($Platform)
        if ($PSCmdlet.ShouldProcess("SafetyState", "Reset Status: $Platform")) {
            Save-SafetyState $State
            Write-Verbose "Safety status reset for $Platform"
        }
    }
}
