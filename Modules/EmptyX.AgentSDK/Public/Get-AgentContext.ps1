
function Get-AgentContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [string]$Query
    )

    try {
        $result = Invoke-AgentSDK -Command "get-context" -Arguments @("--query", $Query)
        return $result
    }
    catch {
        Write-Error "Failed to get context: $_"
    }
}
