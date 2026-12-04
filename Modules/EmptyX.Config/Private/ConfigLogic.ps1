# Core Configuration Logic for EmptyX.Config

$script:DefaultConfigDir = if (Get-Command Get-EXDataRoot -ErrorAction SilentlyContinue) {
    Get-EXDataRoot
}
else {
    Join-Path $HOME '.config\emptyx'
}
$script:ConfigDir = $script:DefaultConfigDir
$script:ConfigPath = Join-Path $script:ConfigDir "modules-config.json"
$script:SecretsPath = Join-Path $script:ConfigDir "secrets.xml"

function Ensure-ConfigDir {
    if (-not (Test-Path -LiteralPath $script:ConfigDir)) {
        New-Item -Path $script:ConfigDir -ItemType Directory -Force | Out-Null
    }
}

function Get-ConfigStore {
    Ensure-ConfigDir
    $resolvedConfigPath = $script:ConfigPath
    if (-not (Test-Path -LiteralPath $resolvedConfigPath) -and $script:ConfigDir -eq $script:DefaultConfigDir) {
        $legacyConfig = Join-Path $HOME '.emptyx\config.json'
        if (Test-Path -LiteralPath $legacyConfig) {
            $resolvedConfigPath = $legacyConfig
        }
    }
    if (Test-Path -LiteralPath $resolvedConfigPath) {
        try {
            $rawContent = Get-Content -LiteralPath $resolvedConfigPath -Raw -Encoding UTF8
            if ([string]::IsNullOrWhiteSpace($rawContent)) {
                throw [System.InvalidOperationException]::new("Configuration file '$resolvedConfigPath' is empty.")
            }
            $parsed = $rawContent | ConvertFrom-Json -AsHashtable
            if ($null -eq $parsed -or -not ($parsed -is [hashtable])) {
                throw [System.InvalidOperationException]::new("Configuration file '$resolvedConfigPath' did not parse to a JSON object.")
            }
            return $parsed
        }
        catch {
            $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
            $backupPath = "$resolvedConfigPath.corrupt.$timestamp.bak"
            try {
                Copy-Item -LiteralPath $resolvedConfigPath -Destination $backupPath -Force
            }
            catch {
                Write-Warning "Failed to back up corrupt config '$resolvedConfigPath' to '$backupPath': $($_.Exception.Message)"
            }
            Write-Warning "Config file '$resolvedConfigPath' is corrupt or empty ($($_.Exception.Message)). Backed up to '$backupPath' and reset to empty store."
            return @{}
        }
    }
    return @{}
}

function Save-ConfigStore {
    param([hashtable]$Config)
    Ensure-ConfigDir
    $tmpPath = "$($script:ConfigPath).tmp.$PID"
    try {
        $Config | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $tmpPath -Encoding UTF8
        Move-Item -LiteralPath $tmpPath -Destination $script:ConfigPath -Force
    }
    catch {
        if (Test-Path -LiteralPath $tmpPath) {
            Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

function ConvertTo-PlainSecretText {
    param($Value)
    if ($Value -is [System.Security.SecureString]) {
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
        try {
            return [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
        }
        finally {
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }
    return $Value
}

function Get-SecretStore {
    Ensure-ConfigDir
    $resolvedSecretsPath = $script:SecretsPath
    if (-not (Test-Path -LiteralPath $resolvedSecretsPath) -and $script:ConfigDir -eq $script:DefaultConfigDir) {
        $legacySecrets = Join-Path $HOME '.emptyx\secrets.xml'
        if (Test-Path -LiteralPath $legacySecrets) {
            $resolvedSecretsPath = $legacySecrets
        }
    }
    if (Test-Path -LiteralPath $resolvedSecretsPath) {
        $RawStore = Import-CliXml -LiteralPath $resolvedSecretsPath
        if ($RawStore -is [hashtable]) {
            $Decrypted = @{}
            foreach ($Mod in $RawStore.Keys) {
                $ModSecrets = $RawStore[$Mod]
                if ($ModSecrets -is [hashtable]) {
                    $Decrypted[$Mod] = @{}
                    foreach ($K in $ModSecrets.Keys) {
                        $Decrypted[$Mod][$K] = ConvertTo-PlainSecretText $ModSecrets[$K]
                    }
                }
                else {
                    $Decrypted[$Mod] = ConvertTo-PlainSecretText $ModSecrets
                }
            }
            return $Decrypted
        }
        return @{}
    }
    return @{}
}

function ConvertTo-EncryptedSecretValue {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Legacy string secrets are converted to SecureString for DPAPI encryption at rest via Export-CliXml.')]
    param($Value)

    if ($null -eq $Value -or $Value -is [System.Security.SecureString]) {
        return $Value
    }
    if ($Value -is [string]) {
        if ($Value.Length -gt 0) {
            return ConvertTo-SecureString -String $Value -AsPlainText -Force
        }
        return $Value
    }
    if ($Value -is [hashtable]) {
        $Result = @{}
        foreach ($K in $Value.Keys) {
            $Result[$K] = ConvertTo-EncryptedSecretValue -Value $Value[$K]
        }
        return $Result
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $Result = @{}
        foreach ($Prop in $Value.PSObject.Properties) {
            $Result[$Prop.Name] = ConvertTo-EncryptedSecretValue -Value $Prop.Value
        }
        return $Result
    }
    return $Value
}

function Assert-NoPlaintextSecretLeaf {
    param($Value, [string]$Path = 'root')
    if ($Value -is [string] -and $Value.Length -gt 0) {
        throw "Refusing to persist plaintext secret string at '$Path'."
    }
    if ($Value -is [hashtable]) {
        foreach ($K in $Value.Keys) {
            Assert-NoPlaintextSecretLeaf -Value $Value[$K] -Path "$Path.$K"
        }
    }
    elseif ($Value -is [System.Management.Automation.PSCustomObject]) {
        foreach ($Prop in $Value.PSObject.Properties) {
            Assert-NoPlaintextSecretLeaf -Value $Prop.Value -Path "$Path.$($Prop.Name)"
        }
    }
}

function Save-SecretStore {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Legacy string secrets are converted to SecureString for DPAPI encryption at rest via Export-CliXml.')]
    param([hashtable]$Secrets)
    Ensure-ConfigDir
    $Encrypted = ConvertTo-EncryptedSecretValue -Value $Secrets
    Assert-NoPlaintextSecretLeaf -Value $Encrypted
    $Encrypted | Export-CliXml $script:SecretsPath
}
