# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  mod :: Quick Module Editor                                                  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Edit-EXModule {
    <#
    .SYNOPSIS
    Quickly edit EmptyX modules using FZF picker.
    .DESCRIPTION
    Lists module source files in the PowerShell Modules directory (excluding vendor and
    virtualenv directories by default) and opens the selected file in the configured editor.
    .PARAMETER Filter
    Optional filter pattern for module file names, folder names, or relative paths.
    .PARAMETER Editor
    Editor to use. Default: code (VS Code).
    .PARAMETER IncludeVendor
    Include third-party vendor, virtualenv, and cache directories in search results.
    .PARAMETER Extension
    File extensions to include. Default: .psm1, .ps1, .psd1, .py, .json.
    .PARAMETER ListOnly
    Return matching compact relative paths without launching FZF or an editor.
    .PARAMETER ModulesPath
    Optional override for the root modules directory to scan.
    .EXAMPLE
    Edit-EXModule
    .EXAMPLE
    mod
    .EXAMPLE
    Edit-EXModule -Filter "Core"
    .EXAMPLE
    Edit-EXModule -IncludeVendor -Extension '.py', '.json' -ListOnly
    #>
    [CmdletBinding()]
    [Alias('mod')]
    param(
        [Parameter(Position = 0)]
        [string]$Filter = '*',

        [Parameter()]
        [string]$Editor = 'code',

        [Parameter()]
        [switch]$IncludeVendor,

        [Parameter()]
        [string[]]$Extension = @('.psm1', '.ps1', '.psd1', '.py', '.json'),

        [Parameter()]
        [switch]$ListOnly,

        [Parameter()]
        [string]$ModulesPath
    )

    $ModulesDir = if ($ModulesPath) {
        $ModulesPath
    }
    else {
        Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    }

    # Validate modules directory exists
    try {
        $null = Assert-EXPath -Path $ModulesDir -Type Directory
    }
    catch {
        Write-EXLog -Message "Modules directory not found: $ModulesDir" -Level Error -Source 'mod'
        return
    }

    $ExcludedDirs = @(
        'Pester',
        'PSFzf',
        'PSReadLine',
        'PSScriptAnalyzer',
        'Terminal-Icons',
        'ZLocation',
        '.venv',
        'venv',
        '__pycache__',
        '.git',
        'node_modules',
        '.pytest_cache'
    )

    $NormalizedExtensions = @(
        $Extension |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        ForEach-Object {
            $trimmed = $_.Trim()
            if (-not $trimmed.StartsWith('.')) { ".$trimmed" } else { $trimmed }
        } |
        Select-Object -Unique
    )

    $ResolvedRoot = (Resolve-Path -LiteralPath $ModulesDir).Path

    $Entries = [System.Collections.Generic.List[object]]::new()
    $AllFiles = Get-ChildItem -LiteralPath $ResolvedRoot -Recurse -File -ErrorAction SilentlyContinue
    foreach ($File in $AllFiles) {
        if ($NormalizedExtensions.Count -gt 0 -and ($NormalizedExtensions -notcontains $File.Extension)) {
            continue
        }

        $RelPath = [System.IO.Path]::GetRelativePath($ResolvedRoot, $File.FullName)
        if (-not $IncludeVendor) {
            $Segments = $RelPath -split '[/\\]'
            if ($Segments.Length -gt 1) {
                $DirSegments = $Segments[0..($Segments.Length - 2)]
                $IsExcluded = $false
                foreach ($Seg in $DirSegments) {
                    if ($ExcludedDirs -contains $Seg) {
                        $IsExcluded = $true
                        break
                    }
                }
                if ($IsExcluded) {
                    continue
                }
            }
        }

        if ($Filter -ne '*') {
            if (($File.Name -notlike $Filter) -and ($File.Directory.Name -notlike $Filter) -and ($RelPath -notlike $Filter)) {
                continue
            }
        }

        $Entries.Add([PSCustomObject]@{
            RelativePath = $RelPath
            FullName     = $File.FullName
        })
    }

    $SortedEntries = @($Entries | Sort-Object -Property RelativePath)

    if ($SortedEntries.Count -eq 0) {
        if (-not $ListOnly) {
            Write-EXLog -Message "No module files found matching filter: $Filter" -Level Warn -Source 'mod'
        }
        return
    }

    if ($ListOnly) {
        return @($SortedEntries | ForEach-Object { $_.RelativePath })
    }

    # Check for FZF
    if (-not (Get-Command -Name 'fzf' -ErrorAction SilentlyContinue)) {
        Write-EXLog -Message 'FZF not installed. Listing files instead.' -Level Warn -Source 'mod'
        $SortedEntries | Select-Object RelativePath, FullName | Format-Table -AutoSize
        return
    }

    # Use FZF to select a file to edit with compact relative paths
    $EscapedRoot = $ResolvedRoot -replace "'", "''"
    $PreviewCmd = if (Get-Command -Name 'bat' -ErrorAction SilentlyContinue) {
        "bat --style=numbers --color=always --line-range :30 `"$ResolvedRoot/{}`""
    }
    else {
        "pwsh -NoProfile -Command `"Get-Content -LiteralPath (Join-Path '$EscapedRoot' '{}') -TotalCount 30`""
    }

    $Selection = $SortedEntries |
        ForEach-Object { $_.RelativePath } |
        fzf --prompt='[EmptyX] Edit Module > ' --height=40% --reverse --preview="$PreviewCmd"

    if ($Selection) {
        $FullPath = Join-Path $ResolvedRoot $Selection
        Write-EXLog -Message "Opening: $FullPath" -Level Info -Source 'mod'
        & $Editor $FullPath
    }
}

Set-Alias -Name mod -Value Edit-EXModule -Scope Global
