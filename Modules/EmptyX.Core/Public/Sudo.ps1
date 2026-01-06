# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  sudo :: Elevated Execution                                                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Invoke-Elevated {
    <#
    .SYNOPSIS
    Run a command as Administrator.
    .DESCRIPTION
    Executes commands with elevated privileges. Uses gsudo if available,
    otherwise falls back to native UAC elevation.
    .PARAMETER Command
    The command or script block to execute elevated.
    .PARAMETER NoExit
    If set, keeps the elevated window open after execution.
    .EXAMPLE
    sudo { Get-Process }
    .EXAMPLE
    sudo -Command "netstat -an"
    .EXAMPLE
    Invoke-Elevated -Command { Install-Module Pester } -NoExit
    #>
    [CmdletBinding()]
    [Alias('sudo')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromRemainingArguments)]
        [object]$Command,

        [Parameter()]
        [switch]$NoExit
    )
    
    # Convert scriptblock to string if needed
    $CommandString = if ($Command -is [scriptblock]) {
        $Command.ToString()
    }
    else {
        $Command -join ' '
    }
    
    # Prefer gsudo if available (better integration)
    if (Get-Command gsudo -ErrorAction SilentlyContinue) {
        Write-EXLog -Message "Executing elevated via gsudo: $CommandString" -Level Info -Source "sudo"
        gsudo pwsh -Command $CommandString
    }
    else {
        # Native elevation via UAC
        Write-EXLog -Message "Executing elevated via UAC: $CommandString" -Level Info -Source "sudo"
        
        $Arguments = @("-Command", $CommandString)
        if ($NoExit) {
            $Arguments = @("-NoExit") + $Arguments
        }
        
        Start-Process pwsh -Verb RunAs -ArgumentList $Arguments
    }
}

Set-Alias -Name sudo -Value Invoke-Elevated -Scope Global
