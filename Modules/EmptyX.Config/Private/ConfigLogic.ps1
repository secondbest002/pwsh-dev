# Core Configuration Logic for EmptyX.Config

$script:ConfigDir = Join-Path $Home ".emptyx"
$script:ConfigPath = Join-Path $script:ConfigDir "config.json"
$script:SecretsPath = Join-Path $script:ConfigDir "secrets.xml"

function Ensure-ConfigDir {
    if (-not (Test-Path $script:ConfigDir)) {
        New-Item -Path $script:ConfigDir -ItemType Directory -Force | Out-Null
    }
}

function Get-ConfigStore {
    Ensure-ConfigDir
    if (Test-Path $script:ConfigPath) {
        return Get-Content $script:ConfigPath -Raw | ConvertFrom-Json -AsHashtable
    }
    return @{}
}

function Save-ConfigStore {
    param([hashtable]$Config)
    Ensure-ConfigDir
    $Config | ConvertTo-Json -Depth 5 | Set-Content $script:ConfigPath
}

function Get-SecretStore {
    Ensure-ConfigDir
    if (Test-Path $script:SecretsPath) {
        return Import-CliXml $script:SecretsPath
    }
    return @{}
}

function Save-SecretStore {
    param([hashtable]$Secrets)
    Ensure-ConfigDir
    $Secrets | Export-CliXml $script:SecretsPath
}
