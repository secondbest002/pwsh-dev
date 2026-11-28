function Set-EmptyXConfig {
    <#
    .SYNOPSIS
        Sets a configuration value or secret for an EmptyX module.
    .DESCRIPTION
        Stores a key-value pair in the centralized EmptyX configuration store.
        If the -Secret switch is used, the value is stored in the encrypted
        secrets store (using Windows DPAPI via Export-CliXml).
    .PARAMETER Module
        The name of the module (e.g., 'Gemini', 'Theme').
        Used as a namespace to avoid collisions.
    .PARAMETER Key
        The configuration key name.
    .PARAMETER Value
        The value to store. If -Secret is used, this will be encrypted.
    .PARAMETER Secret
        Switch to indicate this value should be stored encrypted.
    .EXAMPLE
        Set-EmptyXConfig -Module Gemini -Key ApiKey -Value "sk-..." -Secret
    .EXAMPLE
        Set-EmptyXConfig -Module Theme -Key PrimaryColor -Value "#88c0d0"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Module,

        [Parameter(Mandatory = $true)]
        [string]$Key,

        [Parameter(Mandatory = $true)]
        [string]$Value,

        [switch]$Secret
    )

    process {
        if ($Secret) {
            $Store = Get-SecretStore
            if (-not $Store.ContainsKey($Module)) {
                $Store[$Module] = @{}
            }
            $Store[$Module][$Key] = $Value
            Save-SecretStore -Secrets $Store
            Write-SereneLog -Message "Secret stored securely for [$Module]: $Key" -Style "Success"
        }
        else {
            $Store = Get-ConfigStore
            if (-not $Store.ContainsKey($Module)) {
                $Store[$Module] = @{}
            }
            $Store[$Module][$Key] = $Value
            Save-ConfigStore -Config $Store
            Write-SereneLog -Message "Configuration saved for [$Module]: $Key" -Style "Success"
        }
    }
}
