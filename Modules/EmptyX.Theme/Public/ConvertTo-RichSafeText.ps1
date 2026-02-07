function ConvertTo-RichSafeText {
    <#
    .SYNOPSIS
        Escapes text for safe use in Rich markup strings.
    .DESCRIPTION
        Converts [ and ] to [[ and ]] respectively, which Rich interprets as literal brackets.
        Use this function when embedding user-provided content into Rich markup strings.
    .PARAMETER Text
        The text to escape.
    .EXAMPLE
        $SafeTitle = ConvertTo-RichSafeText -Text "Video [4K] Edition"
        # Returns: "Video [[4K]] Edition"
    .EXAMPLE
        $SafeTitle = "My [PC] Game" | ConvertTo-RichSafeText
        # Pipeline support - Returns: "My [[PC]] Game"
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    process {
        if ([string]::IsNullOrEmpty($Text)) { return $Text }
        return $Text.Replace('[', '[[').Replace(']', ']]')
    }
}
