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
    
    if (Test-Path -LiteralPath $PROFILE) {
        Write-EXLog -Message "Reloading profile: $PROFILE" -Level Info -Source "Profile"
        $escapedProfile = $PROFILE.Replace("'", "''")
        $profileMod = New-Module -Name '__EmptyXProfileReload' -ScriptBlock ([scriptblock]::Create(". '$escapedProfile'; Export-ModuleMember -Function * -Alias * -Variable *"))
        $excludedVars = @(
            'PROFILE', 'PSBoundParameters', 'PSScriptRoot', 'PSCommandPath', 'MyInvocation',
            'args', 'input', '_', 'null', 'true', 'false',
            'ErrorActionPreference', 'VerbosePreference', 'DebugPreference',
            'WarningPreference', 'InformationPreference', 'ProgressPreference',
            'ConfirmPreference', 'WhatIfPreference'
        )
        foreach ($entry in $profileMod.ExportedFunctions.GetEnumerator()) {
            Set-Item -Path "Function:\Global:$($entry.Key)" -Value $entry.Value.ScriptBlock -Force
        }
        foreach ($entry in $profileMod.ExportedAliases.GetEnumerator()) {
            Set-Alias -Name $entry.Key -Value $entry.Value.Definition -Scope Global -Force
        }
        foreach ($entry in $profileMod.ExportedVariables.GetEnumerator()) {
            if ($entry.Key -notin $excludedVars) {
                Set-Variable -Name $entry.Key -Value $entry.Value.Value -Scope Global -Force -ErrorAction SilentlyContinue
            }
        }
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
    
    if (Test-Path -LiteralPath $PROFILE) {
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
