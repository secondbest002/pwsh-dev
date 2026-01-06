# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Update-Library.ps1 :: Knowledge Indexer                                      ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Update-Library {
    <#
    .SYNOPSIS
    Scan and index module documentation for the Librarian.
    
    .DESCRIPTION
    Scans configured module directories for documentation files (*.md) and
    builds a searchable index for the Librarian to use.
    
    .PARAMETER Path
    Optional path to scan. Defaults to PowerShell Modules directory.
    
    .PARAMETER Verbose
    Show detailed progress.
    
    .EXAMPLE
    Update-Library
    
    .EXAMPLE
    Update-Library -Path "C:\MyModules"
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Path = (Join-Path $env:USERPROFILE "Documents\PowerShell\Modules")
    )
    
    Write-SereneLog -Message "Scanning: $Path" -Style "info" -Icon $Script:LibIcons.Search
    
    $Index = [System.Collections.Generic.List[PSCustomObject]]::new()
    
    # Find all module directories
    $ModuleDirs = Get-ChildItem -Path $Path -Directory -ErrorAction SilentlyContinue | Where-Object {
        Test-Path (Join-Path $_.FullName "*.psd1")
    }
    
    foreach ($Module in $ModuleDirs) {
        Write-Verbose "Indexing: $($Module.Name)"
        
        # Index module manifest (basic info)
        $ManifestPath = Get-ChildItem -Path $Module.FullName -Filter "*.psd1" | Select-Object -First 1
        if ($ManifestPath) {
            try {
                $Manifest = Import-PowerShellDataFile -Path $ManifestPath.FullName -ErrorAction Stop
                $Index.Add([PSCustomObject]@{
                        Topic    = $Module.Name
                        Path     = $ManifestPath.FullName
                        Type     = "Module"
                        Keywords = $Manifest.Description
                    })
            }
            catch {
                Write-Verbose "Could not parse manifest: $($Module.Name)"
            }
        }
        
        # Index Docs folder
        $DocsPath = Join-Path $Module.FullName "Docs"
        if (Test-Path $DocsPath) {
            $DocFiles = Get-ChildItem -Path $DocsPath -Filter "*.md" -Recurse -ErrorAction SilentlyContinue
            foreach ($Doc in $DocFiles) {
                $TopicName = [System.IO.Path]::GetFileNameWithoutExtension($Doc.Name)
                $Index.Add([PSCustomObject]@{
                        Topic    = "$($Module.Name)/$TopicName"
                        Path     = $Doc.FullName
                        Type     = "Documentation"
                        Keywords = $TopicName
                    })
            }
        }
        
        # Index Public functions
        $PublicPath = Join-Path $Module.FullName "Public"
        if (Test-Path $PublicPath) {
            $PublicFiles = Get-ChildItem -Path $PublicPath -Filter "*.ps1" -ErrorAction SilentlyContinue
            foreach ($Func in $PublicFiles) {
                $FuncName = [System.IO.Path]::GetFileNameWithoutExtension($Func.Name)
                $Index.Add([PSCustomObject]@{
                        Topic    = "$($Module.Name)/$FuncName"
                        Path     = $Func.FullName
                        Type     = "Function"
                        Keywords = $FuncName
                    })
            }
        }
    }
    
    # Save index
    $IndexPath = $Script:LibrarianConfig.IndexPath
    $IndexDir = Split-Path $IndexPath -Parent
    if (-not (Test-Path $IndexDir)) {
        New-Item -ItemType Directory -Path $IndexDir -Force | Out-Null
    }
    
    if ($PSCmdlet.ShouldProcess($IndexPath, "Save library index")) {
        $Index | ConvertTo-Json -Depth 5 | Set-Content $IndexPath -Encoding UTF8
        Write-SereneLog -Message "Indexed $($Index.Count) entries." -Style "success" -Icon $Script:LibIcons.Success
    
        # Show summary table
        $Summary = [System.Collections.Generic.List[object]]::new()
        $Index | Group-Object -Property Type | ForEach-Object {
            $Summary.Add(@($_.Name, $_.Count.ToString()))
        }
        
        Write-LibrarianTable -Title "Library Index" -Columns @("Type", "Count") -Rows $Summary
    }
}
