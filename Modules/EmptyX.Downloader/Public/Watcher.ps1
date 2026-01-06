# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Watcher.ps1 :: Subscription Manager & Automated Harvesting                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# ─────────────────────────────────────────────────────────────────────────────
# INTERNAL HELPERS
# ─────────────────────────────────────────────────────────────────────────────
function Get-DLSubscriptionPath {
    return Get-DLConfig -Key "SubscriptionPath"
}

function Save-DLSubscriptions {
    param($Subs)
    $Path = Get-DLSubscriptionPath
    $Dir = Split-Path $Path -Parent
    if (-not (Test-Path $Dir)) { New-Item -Path $Dir -ItemType Directory -Force | Out-Null }

    $Subs | ConvertTo-Json -Depth 5 | Set-Content -Path $Path -Encoding UTF8
}

function Get-DLSubscriptionInternal {
    $Path = Get-DLSubscriptionPath
    if (Test-Path $Path) {
        try {
            return @(Get-Content -Path $Path -Raw -ErrorAction Stop | ConvertFrom-Json)
        }
        catch {
            return @()
        }
    }
    return @()
}

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC FUNCTIONS
# ─────────────────────────────────────────────────────────────────────────────
function Add-DLSubscription {
    <#
    .SYNOPSIS
        Adds a user to the rigorous monitoring list.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Username,

        [Parameter(Position = 1)]
        [ValidateSet("Instagram")]
        [string]$Platform = "Instagram"
    )

    $Subs = Get-DLSubscriptionInternal

    # Check duplicate
    if ($Subs.Username -contains $Username) {
        Write-SereneLog "👁️  $Username is already being watched." -Style Warning
        return
    }

    $NewSub = [PSCustomObject]@{
        Username    = $Username
        Platform    = $Platform
        AddedAt     = (Get-Date)
        LastChecked = $null
    }

    $Subs += $NewSub
    Save-DLSubscriptions -Subs $Subs

    Write-SereneLog "👁️  Now watching: $Username" -Style Success
}

function Get-DLSubscription {
    <#
    .SYNOPSIS
        Lists all active subscriptions.
    #>
    [CmdletBinding()]
    param()

    $Subs = Get-DLSubscriptionInternal
    if ($Subs.Count -eq 0) {
        Write-SereneLog "Watchlist is empty." -Style Muted
        return
    }

    # Visual Table
    Invoke-EXVS -Type table -Data $Subs -Title "Feature: The Silent Watcher" -Properties @("Username", "Platform", "LastChecked", "AddedAt")
}

function Remove-DLSubscription {
    <#
    .SYNOPSIS
        Removes a user from the watchlist.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Username
    )

    $Subs = Get-DLSubscriptionInternal
    $Target = $Subs | Where-Object { $_.Username -eq $Username }

    if (-not $Target) {
        Write-SereneLog "User $Username not found in watchlist." -Style Error
        return
    }

    $NewSubs = $Subs | Where-Object { $_.Username -ne $Username }
    Save-DLSubscriptions -Subs $NewSubs

    Write-SereneLog "Stopped watching $Username." -Style Success
}

function Invoke-DLWatch {
    <#
    .SYNOPSIS
        The Watcher Loop. Checks eligible subscriptions for updates.
        Applies 'Smart Update' (checking only recent posts) and 'Time Jitter'.
    #>
    [CmdletBinding()]
    param(
        [int]$IntervalHours = 6,
        [switch]$Force
    )

    $Subs = Get-DLSubscriptionInternal
    if ($Subs.Count -eq 0) {
        Write-SereneLog "No subscriptions to watch." -Style Muted
        return
    }

    Write-SereneLog "👁️  Silent Watcher Active: Scanning $($Subs.Count) targets..." -Style Info

    foreach ($Sub in $Subs) {
        $ShouldRun = $false

        if (-not $Sub.LastChecked) {
            $ShouldRun = $true
        }
        else {
            $Last = [DateTime]$Sub.LastChecked

            # Add Jitter: +/- 45 mins (random)
            $JitterMins = Get-Random -Min -45 -Max 45
            $NextCheck = $Last.AddHours($IntervalHours).AddMinutes($JitterMins)

            if ((Get-Date) -ge $NextCheck) {
                $ShouldRun = $true
            }
            elseif ($Force) {
                $ShouldRun = $true
                Write-Verbose "Force Check: $Username"
            }
            else {
                Write-Verbose "Skipping $($Sub.Username) (Next check: $NextCheck)"
            }
        }

        if ($ShouldRun) {
            Write-SereneLog "Checking $($Sub.Username) (Smart Update)..." -Style Info

            try {
                # Ensure Get-Instagram is available
                if (Get-Command Get-Instagram -ErrorAction SilentlyContinue) {
                    Get-Instagram -Target $Sub.Username -SmartUpdate -EmergencyMode

                    # Update Timestamp
                    $Sub.LastChecked = (Get-Date)
                    Save-DLSubscriptions -Subs $Subs

                    # Verify Safety Status between runs
                    if (Get-Command Test-SafetyStatus -ErrorAction SilentlyContinue) {
                        Test-SafetyStatus # Will block if soft bas detected
                    }

                    # Small sleep between users to mimic human browsing
                    $Sleep = Get-Random -Min 10 -Max 30
                    Start-Sleep -Seconds $Sleep
                }
                else {
                    Write-Warning "Get-Instagram cmdlet not found!"
                }
            }
            catch {
                Write-Error "Failed to watch $($Sub.Username): $_"
            }
        }
    }

    Write-SereneLog "Watcher Cycle Complete." -Style Success
}
