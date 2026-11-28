function Get-HiddenItem {
    <#
    .SYNOPSIS
    Lists hidden files and directories in a specified folder.
    .DESCRIPTION
    Retrieves all files and folders that have the Hidden attribute set.
    Uses structured logging (Write-EXLog) to show operation summary.
    .PARAMETER Path
    The directory path to search. Default is the current directory ('.').
    .EXAMPLE
    Get-HiddenItem
    .EXAMPLE
    Get-HiddenItem -Path "C:\Users\EmptyX\Downloads"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)]
        [string]$Path = "."
    )

    process {
        $resolvedPath = $null
        try {
            $resolvedPath = Resolve-Path -Path $Path -ErrorAction Stop
        }
        catch {
            Write-EXLog -Message "Failed to resolve path '$Path': $($_.Exception.Message)" -Level Warn -Source "EmptyX.Core"
            return
        }

        $absolutePath = $resolvedPath.ProviderPath

        if (-not (Test-Path -LiteralPath $absolutePath)) {
            Write-EXLog -Message "Directory does not exist: '$absolutePath'" -Level Warn -Source "EmptyX.Core"
            return
        }

        try {
            $hiddenItems = Get-ChildItem -LiteralPath $absolutePath -Force -ErrorAction Stop | 
                Where-Object { ($_.Attributes -band [System.IO.FileAttributes]::Hidden) -eq [System.IO.FileAttributes]::Hidden }

            $count = if ($hiddenItems) { @($hiddenItems).Count } else { 0 }
            Write-EXLog -Message "Found $count hidden item(s) in '$absolutePath'" -Level Info -Source "EmptyX.Core"

            if ($hiddenItems) {
                return $hiddenItems
            }
        }
        catch {
            Write-EXLog -Message "Failed to list hidden items in '$absolutePath': $($_.Exception.Message)" -Level Error -Source "EmptyX.Core"
        }
    }
}
