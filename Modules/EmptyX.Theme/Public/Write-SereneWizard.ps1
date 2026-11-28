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
    
    .PARAMETER AllowBack
    Enables stepping backward to the previous step ('<' on input steps; Esc/$null on interactive choice steps).

    .PARAMETER ConfirmSummary
    Displays a summary table of collected answers and asks for confirmation before returning.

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
        [array]$Steps,

        [Parameter()]
        [switch]$AllowBack,

        [Parameter()]
        [switch]$ConfirmSummary
    )
    
    # Show wizard header
    Write-SereneRule -Label $Title -Style "accent"
    Write-Host ""
    
    $Results = @{}
    $Idx = 0
    $History = [System.Collections.Generic.Stack[int]]::new()
    
    :wizardLoop while ($Idx -lt $Steps.Count) {
        $Step = $Steps[$Idx]
        if ($Step.when -is [scriptblock]) {
            if (-not (& $Step.when $Results)) {
                $Idx++
                continue
            }
        }

        $StepNum = $Idx + 1
        $StepName = $Step.name
        $BackHint = if ($AllowBack -and $History.Count -gt 0) {
            if ($Step.type -eq "input") { " ('<' back)" }
            elseif ($Step.type -in @("select", "multiselect", "fuzzy")) { " (Esc back)" }
            else { "" }
        }
        else { "" }
        $StepMessage = "[$StepNum/$($Steps.Count)] $($Step.message)$BackHint"
        
        switch ($Step.type) {
            "input" {
                $Params = @{ Message = $StepMessage }
                if ($Step.default) { $Params["Default"] = $Step.default }
                if ($Step.validate) { $Params["Validate"] = $Step.validate }
                if ($Step.password) { $Params["Password"] = $true }
                $Val = Read-SereneInput @Params
                if ($AllowBack -and $History.Count -gt 0 -and $Val -eq "<") {
                    $Idx = $History.Pop()
                    continue wizardLoop
                }
                $Results[$StepName] = $Val
            }
            "confirm" {
                $Default = if ($null -ne $Step.default) { $Step.default } else { $true }
                $Results[$StepName] = Read-SereneConfirm -Message $StepMessage -Default $Default
            }
            "select" {
                $Params = @{ Message = $StepMessage; Choices = $Step.choices }
                if ($Step.default) { $Params["Default"] = $Step.default }
                $Val = Read-SereneChoice @Params
                if ($AllowBack -and $History.Count -gt 0 -and $null -eq $Val) {
                    $Idx = $History.Pop()
                    continue wizardLoop
                }
                $Results[$StepName] = $Val
            }
            "multiselect" {
                $Params = @{ Message = $StepMessage; Choices = $Step.choices }
                if ($Step.selected) { $Params["Selected"] = $Step.selected }
                $Val = Read-SereneMultiSelect @Params
                if ($AllowBack -and $History.Count -gt 0 -and $null -eq $Val) {
                    $Idx = $History.Pop()
                    continue wizardLoop
                }
                $Results[$StepName] = $Val
            }
            "fuzzy" {
                $Val = Read-SereneFuzzySelect -Message $StepMessage -Choices $Step.choices
                if ($AllowBack -and $History.Count -gt 0 -and $null -eq $Val) {
                    $Idx = $History.Pop()
                    continue wizardLoop
                }
                $Results[$StepName] = $Val
            }
        }
        
        $History.Push($Idx)
        $Idx++
        Write-Host ""
    }

    if ($ConfirmSummary -and $Results.Count -gt 0) {
        Write-SereneTable -Title "$Title — Summary" -Data $Results
        if (-not (Read-SereneConfirm -Message "Confirm these settings?" -Default $true)) {
            return $null
        }
    }
    
    # Show completion
    Write-SereneRule -Label "Complete" -Style "success"
    
    return $Results
}
