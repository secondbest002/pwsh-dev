function Write-SereneSpace {
    <#
    .SYNOPSIS
        Writes vertical breathing room to the console.
    .DESCRIPTION
        Creates empty lines for visual spacing between UI elements.
        Avoids validation errors from Write-SereneLog which requires non-empty messages.
    .PARAMETER Lines
        Number of empty lines to write. Default is 1.
    .EXAMPLE
        Write-SereneSpace
        # Writes 1 empty line
    .EXAMPLE
        Write-SereneSpace -Lines 2
        # Writes 2 empty lines for more breathing room
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'This module provides the theme and output system.')]
    param(
        [Parameter(Position = 0)]
        [ValidateRange(1, 10)]
        [int]$Lines = 1
    )
    
    1..$Lines | ForEach-Object { Write-Host "" }
}
