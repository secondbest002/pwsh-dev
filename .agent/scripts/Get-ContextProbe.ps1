function Get-ContextProbe {
    <#
    .SYNOPSIS
        Smart Context Probe for gathering relevant files before reasoning.
    .DESCRIPTION
        Scans the workspace using 'fd' (file search) and 'rg' (content search) to find potentially 
        relevant files for a given query. Used by the Universal Reasoning workflow.
    .PARAMETER Query
        The keyword or concept to search for.
    .PARAMETER Max
        Maximum number of files to return (default 10).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [string]$Query,

        [int]$Max = 10
    )

    Write-Host "🔎 Probing context for: '$Query'..." -ForegroundColor Cyan

    $results = @()

    # 1. Filename Search (fd)
    if (Get-Command fd -ErrorAction SilentlyContinue) {
        $files = fd "$Query" . --max-results $Max
        foreach ($f in $files) {
            $results += [PSCustomObject]@{
                Type = "FileMatch"
                Path = (Resolve-Path $f).Path
                Score = 5
            }
        }
    }

    # 2. Content Search (rg)
    if (Get-Command rg -ErrorAction SilentlyContinue) {
        # Search for content, only listing files (-l), smart case
        $contentFiles = rg -l "$Query" . | Select-Object -First $Max
        foreach ($f in $contentFiles) {
            if (-not ($results.Path -contains (Resolve-Path $f).Path)) {
                $results += [PSCustomObject]@{
                    Type = "ContentMatch"
                    Path = (Resolve-Path $f).Path
                    Score = 3
                }
            }
        }
    }
    
    # 3. Fallback (Get-ChildItem) if tools missing
    if ($results.Count -eq 0) {
        $gciFiles = Get-ChildItem -Recurse -Filter "*$Query*" -ErrorAction SilentlyContinue | Select-Object -First $Max
        foreach ($f in $gciFiles) {
            $results += [PSCustomObject]@{
                Type = "NativeMatch"
                Path = $f.FullName
                Score = 1
            }
        }
    }

    $unique = $results | Sort-Object Path -Unique
    
    if ($unique.Count -eq 0) {
        Write-Warning "No context found for '$Query'."
    } else {
        Write-Host "✅ Found $($unique.Count) candidates:" -ForegroundColor Green
        $unique | Format-Table Type, @{N='Path';E={ $_.Path.Replace($PWD.Path, '') }} -AutoSize
    }

    return $unique
}


