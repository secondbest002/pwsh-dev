# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Profile :: Profile Management Utilities                                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Update-EXProfile {
    <#
    .SYNOPSIS
    Reload the PowerShell profile.
    .DESCRIPTION
    Dot-sources the current user's PowerShell profile to apply changes
    without restarting the terminal.
    .EXAMPLE
    Update-EXProfile
    .EXAMPLE
    reload
    #>
    [CmdletBinding()]
    [Alias('reload')]
    param()
    
    if (Test-Path $PROFILE) {
        Write-EXLog -Message "Reloading profile: $PROFILE" -Level Info -Source "Profile"
        . $PROFILE
        Write-EXLog -Message "Profile reloaded successfully!" -Level Info -Source "Profile"
    }
    else {
        Write-EXLog -Message "Profile not found: $PROFILE" -Level Warn -Source "Profile"
    }
}

function Edit-EXProfile {
    <#
    .SYNOPSIS
    Open the PowerShell profile in VS Code.
    .EXAMPLE
    Edit-EXProfile
    #>
    [CmdletBinding()]
    param()
    
    if (Test-Path $PROFILE) {
        Write-EXLog -Message "Opening profile: $PROFILE" -Level Info -Source "Profile"
        code $PROFILE
    }
    else {
        Write-EXLog -Message "Profile not found. Creating: $PROFILE" -Level Warn -Source "Profile"
        New-Item -Path $PROFILE -ItemType File -Force | Out-Null
        code $PROFILE
    }
}

Set-Alias -Name reload -Value Update-EXProfile -Scope Global
