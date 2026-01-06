# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  trash :: Safe Delete to Recycle Bin                                         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function Remove-ToRecycleBin {
    <#
    .SYNOPSIS
    Send items to the Recycle Bin instead of permanently deleting.
    .DESCRIPTION
    A safer alternative to Remove-Item that moves files/folders to the 
    Windows Recycle Bin, allowing recovery if needed.
    .PARAMETER Path
    Path(s) to the items to trash. Accepts pipeline input.
    .PARAMETER Force
    If set, suppresses confirmation prompts.
    .EXAMPLE
    Remove-ToRecycleBin -Path ".\old-file.txt"
    .EXAMPLE
    Get-ChildItem *.bak | Remove-ToRecycleBin
    .EXAMPLE
    trash .\temp\*
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [Alias('trash')]
    param(
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Mandatory = $true, Position = 0)]
        [Alias('FullName')]
        [string[]]$Path,

        [Parameter()]
        [switch]$Force
    )
    
    begin {
        Add-Type -AssemblyName Microsoft.VisualBasic
    }
    
    process {
        foreach ($Item in $Path) {
            try {
                $ResolvedPath = Assert-EXPath -Path $Item -Type Any -AllowEmpty
                
                if (-not $ResolvedPath) {
                    Write-EXLog -Message "Skipping empty path" -Level Debug -Source "trash"
                    continue
                }
                
                $ItemInfo = Get-Item $ResolvedPath
                $ItemType = if ($ItemInfo.PSIsContainer) { "Directory" } else { "File" }
                
                if ($PSCmdlet.ShouldProcess($ResolvedPath, "Move to Recycle Bin")) {
                    Write-EXLog -Message "Trashing $ItemType`: $ResolvedPath" -Level Info -Source "trash"
                    
                    if ($ItemInfo.PSIsContainer) {
                        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(
                            $ResolvedPath, 
                            'OnlyErrorDialogs', 
                            'SendToRecycleBin'
                        )
                    }
                    else {
                        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(
                            $ResolvedPath, 
                            'OnlyErrorDialogs', 
                            'SendToRecycleBin'
                        )
                    }
                }
            }
            catch {
                Write-EXLog -Message "Failed to trash: $Item. Error: $_" -Level Error -Source "trash"
            }
        }
    }
}

# Legacy alias
Set-Alias -Name trash -Value Remove-ToRecycleBin -Scope Global
