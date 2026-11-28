function Show-File {
    <#
    .SYNOPSIS
    Unhides a file or directory on Windows by removing its Hidden attribute.
    .DESCRIPTION
    Unhides one or more specified files or folders. Uses structured logging (Write-EXLog)
    to provide aesthetic terminal feedback.
    .PARAMETER Path
    Specifies the path to the files or folders to unhide. Supports wildcards.
    .EXAMPLE
    Show-File -Path "secret.txt"
    .EXAMPLE
    "confidential.docx" | Unhide-File
    #>
    [CmdletBinding()]
    [Alias('Unhide-File', 'unhide')]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [string[]]$Path
    )

    process {
        foreach ($p in $Path) {
            $items = $null
            try {
                if ($p -match '[\*\?]') {
                    $items = @(Get-Item -Path $p -Force -ErrorAction Stop)
                }
                else {
                    $items = @(Get-Item -LiteralPath $p -Force -ErrorAction Stop)
                }
            }
            catch {
                Write-EXLog -Message "Failed to resolve path '$p': $($_.Exception.Message)" -Level Warn -Source "EmptyX.Core"
                continue
            }

            foreach ($item in $items) {
                $absolutePath = $item.FullName

                try {
                    if (($item.Attributes -band [System.IO.FileAttributes]::Hidden) -eq [System.IO.FileAttributes]::Hidden) {
                        # Remove Hidden flag
                        $item.Attributes = $item.Attributes -band -bnot [System.IO.FileAttributes]::Hidden
                        Write-EXLog -Message "Successfully unhid path: '$absolutePath'" -Level Info -Source "EmptyX.Core"
                    }
                    else {
                        Write-EXLog -Message "Path is already visible: '$absolutePath'" -Level Debug -Source "EmptyX.Core"
                    }
                }
                catch {
                    Write-EXLog -Message "Failed to unhide path '$absolutePath': $($_.Exception.Message)" -Level Error -Source "EmptyX.Core"
                }
            }
        }
    }
}
