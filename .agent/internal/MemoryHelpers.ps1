<#
.SYNOPSIS
    Memory management helpers for Project Internal Trinity.
#>

$ScratchpadPath = "$PSScriptRoot/../memories/scratchpad.json"

function Get-EXMemory {
    param([string]$Key)
    if (-not (Test-Path $ScratchpadPath)) { return $null }
    $Data = Get-Content $ScratchpadPath | ConvertFrom-Json
    if ($Key) { return $Data.modules.$Key }
    return $Data
}

function Set-EXMemory {
    param(
        [Parameter(Mandatory)] [string]$Key,
        [Parameter(Mandatory)] $Value
    )
    $Data = if (Test-Path $ScratchpadPath) { Get-Content $ScratchpadPath | ConvertFrom-Json } else { @{ v = 1; modules = @{} } }
    
    if (-not $Data.modules) { $Data.modules = @{} }
    $Data.modules.$Key = $Value
    $Data.updatedAt = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    
    $Data | ConvertTo-Json -Depth 10 | Out-File -FilePath $ScratchpadPath -Encoding utf8
}

function Update-EXSessionFocus {
    param([string]$Focus)
    $Data = if (Test-Path $ScratchpadPath) { Get-Content $ScratchpadPath | ConvertFrom-Json } else { @{ v = 1; session = @{focus = "" } } }
    $Data.session.focus = $Focus
    $Data.updatedAt = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    $Data | ConvertTo-Json -Depth 10 | Out-File -FilePath $ScratchpadPath -Encoding utf8
}

Export-ModuleMember -Function Get-EXMemory, Set-EXMemory, Update-EXSessionFocus
