# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Ghost.ps1 :: The stealth engine for EmptyX.Downloader                       ║
# ║  Mimics human behavior with randomized jitter and fatigue.                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# PSScriptAnalyzer Suppression: Write-Host used for visuals in fallback mode
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

# ─────────────────────────────────────────────────────────────────────────────
# SCRIPT-LEVEL STATE
# ─────────────────────────────────────────────────────────────────────────────
$Script:GhostActionCount = 0
$Script:GhostNextCoffeeBreak = Get-Random -Minimum 15 -Maximum 25

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE HELPERS
# ─────────────────────────────────────────────────────────────────────────────
function Get-GaussianRandom {
    param(
        [double]$Mean,
        [double]$StdDev
    )
    # Box-Muller transform
    $u1 = 1.0 - (Get-Random -Minimum 0.0 -Maximum 1.0)
    $u2 = 1.0 - (Get-Random -Minimum 0.0 -Maximum 1.0)
    $RandStdNormal = [Math]::Sqrt(-2.0 * [Math]::Log($u1)) * [Math]::Sin(2.0 * [Math]::PI * $u2)
    return $Mean + $StdDev * $RandStdNormal
}

function Invoke-GhostWait {
    param(
        [string]$Message,
        [double]$Seconds
    )
    if ($Seconds -le 0) {
        return
    }
    if (Get-Command Write-SereneLog -ErrorAction SilentlyContinue) {
        Write-SereneLog -Message $Message -Style "Info"
    }
    else {
        Write-Host "  $Message" -ForegroundColor DarkYellow
    }
    Start-Sleep -Seconds $Seconds
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────

function Invoke-GhostNap {
    <#
    .SYNOPSIS
        Takes a short, randomized "nap" between actions.
    .DESCRIPTION
        Waits for a duration based on a mean and jitter.
        Used to simulate human reading/viewing time.
    .PARAMETER BaseSeconds
        Average wait time.
    .PARAMETER Jitter
        Standard deviation for randomness.
    #>
    [CmdletBinding()]
    param(
        [double]$BaseSeconds = 5.0,
        [double]$Jitter = 1.5,
        [switch]$NoFatigue
    )

    # 1. Calculate random duration (Gaussian)
    $Duration = Get-GaussianRandom -Mean $BaseSeconds -StdDev $Jitter

    # 2. Hard limits
    if ($NoFatigue) {
        if ($Duration -lt 0.05) { $Duration = 0.05 }
    }
    else {
        if ($Duration -lt 1.5) { $Duration = 1.5 }
    }
    if ($Duration -gt ($BaseSeconds * 3)) { $Duration = $BaseSeconds * 3 }

    # 3. Increment fatigue counter only for remote-facing actions
    if (-not $NoFatigue) {
        $Script:GhostActionCount++
    }

    # 4. Wait with stealth log
    $IconGhost = [char]0xF6E2 # nf-mdi-ghost
    Invoke-GhostWait -Message "$IconGhost Ghost Nap: $('{0:N2}' -f $Duration)s" -Seconds $Duration

    # 5. Check for Coffee Break
    if (-not $NoFatigue -and $Script:GhostActionCount -ge $Script:GhostNextCoffeeBreak) {
        Invoke-GhostSleep
    }
}

function Invoke-GhostSleep {
    <#
    .SYNOPSIS
        Takes a long "Coffee Break".
    .DESCRIPTION
        Waits for minutes to simulate a user walking away from the computer.
        Resets the fatigue counter.
    #>
    [CmdletBinding()]
    param()

    $Minutes = Get-Random -Minimum 2 -Maximum 5
    $Seconds = $Minutes * 60
    
    $IconCoffee = [char]0xF0F4 # nf-fa-coffee
    $Msg = "$IconCoffee Fatigue high. Taking a coffee break ($Minutes min)..."

    Invoke-GhostWait -Message $Msg -Seconds $Seconds

    # Reset Counters
    $Script:GhostActionCount = 0
    $Script:GhostNextCoffeeBreak = Get-Random -Minimum 15 -Maximum 25
}

function Get-GhostStatus {
    <#
    .SYNOPSIS
        Returns current Ghost engine state.
    #>
    return @{
        ActionCount = $Script:GhostActionCount
        NextBreak   = $Script:GhostNextCoffeeBreak
        IsFatigued  = ($Script:GhostActionCount -gt ($Script:GhostNextCoffeeBreak * 0.8))
    }
}
