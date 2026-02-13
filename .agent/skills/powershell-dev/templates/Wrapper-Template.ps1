<#
.SYNOPSIS
    A brief description of the function.

.DESCRIPTION
    A detailed description of the function and how it interacts with the Python core.

.PARAMETER InputObject
    Accepts input from the pipeline.

.EXAMPLE
    PS C:\> "data" | Start-HybridFunction -Verbose
#>
function Start-HybridFunction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$InputObject,

        [Parameter()]
        [switch]$Force
    )

    begin {
        $ErrorActionPreference = 'Stop'
        Write-Verbose "[Wrapper] Initializing bridge for Start-HybridFunction..."
    }

    process {
        try {
            # 1. Prepare Payload
            $Payload = @{
                action = 'process'
                data   = $InputObject
                force  = $Force.IsPresent
            } | ConvertTo-Json -Compress

            # 2. Invoke Bridge
            Write-Debug "[Bridge] Sending payload: $Payload"
            $RawResponse = Invoke-ProjectCore -Payload $Payload

            # 3. Handle Response
            $Response = $RawResponse | ConvertFrom-Json
            
            if ($Response.status -eq 'success') {
                return $Response.data
            } else {
                throw "Core Error: $($Response.message)"
            }
        }
        catch {
            Write-Error "[Critical] Bridge failure: $($_.Exception.Message)"
            throw $_
        }
    }

    end {
        Write-Verbose "[Wrapper] Process complete."
    }
}
