function Get-EmptyXConfig {
    <#
    .SYNOPSIS
        Retrieves a configuration value or secret for an EmptyX module.
    .DESCRIPTION
        Fetches a key-value pair from the centralized EmptyX configuration store.
        Automatically checks both the general config and secret store.
    .PARAMETER Module
        The name of the module (e.g., 'Gemini', 'Theme').
    .PARAMETER Key
        The configuration key name.
        If omitted, returns all config for the module.
    .PARAMETER List
        Switch to list entire configuration store.
    .EXAMPLE
        Get-EmptyXConfig -Module Gemini -Key ApiKey
    .EXAMPLE
        Get-EmptyXConfig -Module Theme
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Module,

        [Parameter(Mandatory = $false)]
        [string]$Key,

        [switch]$List
    )

    process {
        if ($List) {
            return @{
                Config  = Get-ConfigStore
                Secrets = Get-SecretStore
            }
        }

        if (-not $Module) {
            Write-Error "Module parameter is required unless -List is specified."
            return
        }

        # Check Secrets first
        $SecretStore = Get-SecretStore
        if ($SecretStore.ContainsKey($Module)) {
            if ($Key) {
                if ($SecretStore[$Module].ContainsKey($Key)) {
                    return $SecretStore[$Module][$Key]
                }
            }
            else {
                return $SecretStore[$Module]
            }
        }
        
        # Check Config second
        $ConfigStore = Get-ConfigStore
        if ($ConfigStore.ContainsKey($Module)) {
            if ($Key) {
                if ($ConfigStore[$Module].ContainsKey($Key)) {
                    return $ConfigStore[$Module][$Key]
                }
            }
            else {
                return $ConfigStore[$Module]
            }
        }

        return $null
    }
}
