function Hide-File {
    <#
    .SYNOPSIS
    Hides a file or directory on Windows by setting its Hidden attribute.
    .DESCRIPTION
    Hides one or more specified files or folders. Uses structured logging (Write-EXLog)
    to provide aesthetic terminal feedback.
    .PARAMETER Path
    Specifies the path to the files or folders to hide. Supports wildcards.
    .EXAMPLE
    Hide-File -Path "secret.txt"
    .EXAMPLE
    "confidential.docx" | Hide-File
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [string[]]$Path
    )

    process {
        foreach ($p in $Path) {
            $resolvedPaths = $null
            try {
                $resolvedPaths = Resolve-Path -Path $p -ErrorAction Stop
            }
            catch {
                Write-EXLog -Message "Failed to resolve path '$p': $($_.Exception.Message)" -Level Warn -Source "EmptyX.Core"
                continue
            }

            foreach ($resolvedPath in $resolvedPaths) {
                $absolutePath = $resolvedPath.ProviderPath

                if (-not (Test-Path -LiteralPath $absolutePath)) {
                    Write-EXLog -Message "Path does not exist: '$absolutePath'" -Level Warn -Source "EmptyX.Core"
                    continue
                }

                try {
                    $item = Get-Item -LiteralPath $absolutePath
                    if (($item.Attributes -band [System.IO.FileAttributes]::Hidden) -ne [System.IO.FileAttributes]::Hidden) {
                        $item.Attributes = $item.Attributes -bor [System.IO.FileAttributes]::Hidden
                        Write-EXLog -Message "Successfully hid path: '$absolutePath'" -Level Info -Source "EmptyX.Core"
                    }
                    else {
                        Write-EXLog -Message "Path is already hidden: '$absolutePath'" -Level Debug -Source "EmptyX.Core"
                    }
                }
                catch {
                    Write-EXLog -Message "Failed to hide path '$absolutePath': $($_.Exception.Message)" -Level Error -Source "EmptyX.Core"
                }
            }
        }
    }
}
