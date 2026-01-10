function Write-SereneDiff {
    <#
    .SYNOPSIS
    Renders a diff with git-style +/- coloring.
    
    .PARAMETER Diff
    Raw diff text in unified diff format.
    
    .PARAMETER Old
    Original text (to generate diff from).
    
    .PARAMETER New
    Modified text (to generate diff from).
    
    .PARAMETER Title
    Title for the diff panel.
    
    .EXAMPLE
    Write-SereneDiff -Old "hello world" -New "hello universe" -Title "Config Change"
    
    .EXAMPLE
    git diff HEAD~1 | Write-SereneDiff
    #>
    [CmdletBinding(DefaultParameterSetName = "DiffText")]
    param(
        [Parameter(ParameterSetName = "DiffText", Position = 0, ValueFromPipeline)]
        [string]$Diff,
        
        [Parameter(ParameterSetName = "Compare", Mandatory)]
        [string]$Old,
        
        [Parameter(ParameterSetName = "Compare", Mandatory)]
        [string]$New,
        
        [Parameter()]
        [string]$Title = "Diff"
    )
    
    $Payload = @{ title = $Title }
    
    if ($PSCmdlet.ParameterSetName -eq "Compare") {
        $Payload["old"] = $Old
        $Payload["new"] = $New
    }
    else {
        $Payload["diff"] = $Diff
    }
    
    Invoke-EXVS -Mode diff -Payload $Payload
}
