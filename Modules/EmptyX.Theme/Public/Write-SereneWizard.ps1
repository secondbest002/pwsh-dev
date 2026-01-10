function Write-SereneWizard {
    <#
    .SYNOPSIS
    Runs a multi-step setup wizard with prompts.
    
    .DESCRIPTION
    Combines interactive prompts into a wizard flow. Returns a hashtable
    of all collected values.
    
    .PARAMETER Title
    Wizard title.
    
    .PARAMETER Steps
    Array of step definitions. Each step is a hashtable with:
    - name: Key for the result
    - message: Prompt message
    - type: 'input', 'confirm', 'select'
    - choices: (for select) array of choices
    - default: default value
    - validate: (for input) validation type
    
    .EXAMPLE
    $result = Write-SereneWizard -Title "Project Setup" -Steps @(
        @{name="name"; message="Project name"; type="input"; validate="nonempty"},
        @{name="type"; message="Project type"; type="select"; choices=@("Module","Script")},
        @{name="tests"; message="Include tests?"; type="confirm"; default=$true}
    )
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Wizard uses host write for prompts.')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Title,
        
        [Parameter(Mandatory, Position = 1)]
        [array]$Steps
    )
    
    # Show wizard header
    Write-SereneRule -Label $Title -Style "accent"
    Write-Host ""
    
    $Results = @{}
    $StepNum = 0
    
    foreach ($Step in $Steps) {
        $StepNum++
        $StepName = $Step.name
        $StepMessage = "[$StepNum/$($Steps.Count)] $($Step.message)"
        
        switch ($Step.type) {
            "input" {
                $Params = @{ Message = $StepMessage }
                if ($Step.default) { $Params["Default"] = $Step.default }
                if ($Step.validate) { $Params["Validate"] = $Step.validate }
                if ($Step.password) { $Params["Password"] = $true }
                $Results[$StepName] = Read-SereneInput @Params
            }
            "confirm" {
                $Default = if ($null -ne $Step.default) { $Step.default } else { $true }
                $Results[$StepName] = Read-SereneConfirm -Message $StepMessage -Default $Default
            }
            "select" {
                $Params = @{ Message = $StepMessage; Choices = $Step.choices }
                if ($Step.default) { $Params["Default"] = $Step.default }
                $Results[$StepName] = Read-SereneChoice @Params
            }
        }
        
        Write-Host ""
    }
    
    # Show completion
    Write-SereneRule -Label "Complete" -Style "success"
    
    return $Results
}
