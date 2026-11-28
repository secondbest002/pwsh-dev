# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  mod :: Quick Module Editor                                                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Edit-EXModule {
    <#
    .SYNOPSIS
    Quickly edit EmptyX modules using FZF picker.
    .DESCRIPTION
    Lists all .psm1 and .ps1 files in the PowerShell Modules directory
    and opens the selected one in VS Code.
    .PARAMETER Filter
    Optional filter pattern for module names.
    .PARAMETER Editor
    Editor to use. Default: code (VS Code).
    .EXAMPLE
    Edit-EXModule
    .EXAMPLE
    mod
    .EXAMPLE
    Edit-EXModule -Filter "Core"
    #>
    [CmdletBinding()]
    [Alias('mod')]
    param(
        [Parameter(Position = 0)]
        [string]$Filter = "*",

        [Parameter()]
        [string]$Editor = "code"
    )
    
    $ModulesDir = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    
    # Validate modules directory exists
    try {
        $null = Assert-EXPath -Path $ModulesDir -Type Directory
    }
    catch {
        Write-EXLog -Message "Modules directory not found: $ModulesDir" -Level Error -Source "mod"
        return
    }
    
    # Get all PowerShell module files
    $Files = Get-ChildItem $ModulesDir -Recurse -Include "*.psm1", "*.ps1" | 
    Where-Object { $_.Name -like $Filter -or $_.Directory.Name -like $Filter }
    
    if (-not $Files) {
        Write-EXLog -Message "No module files found matching filter: $Filter" -Level Warn -Source "mod"
        return
    }
    
    # Check for FZF
    if (-not (Get-Command fzf -ErrorAction SilentlyContinue)) {
        Write-EXLog -Message "FZF not installed. Listing files instead." -Level Warn -Source "mod"
        $Files | Select-Object FullName | Format-Table -AutoSize
        return
    }
    
    # Use FZF to select a file to edit
    $PreviewCmd = if (Get-Command bat -ErrorAction SilentlyContinue) {
        'bat --style=numbers --color=always --line-range :30 {}'
    }
    else {
        'pwsh -NoProfile -Command "Get-Content -LiteralPath ''{}'' -TotalCount 30"'
    }
    $Selection = $Files | ForEach-Object { $_.FullName } | 
    fzf --prompt="[EmptyX] Edit Module > " --height=40% --reverse --preview="$PreviewCmd"
    
    if ($Selection) {
        Write-EXLog -Message "Opening: $Selection" -Level Info -Source "mod"
        & $Editor $Selection
    }
}

Set-Alias -Name mod -Value Edit-EXModule -Scope Global
