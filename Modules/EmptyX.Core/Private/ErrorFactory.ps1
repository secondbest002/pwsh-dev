# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  ErrorFactory.ps1 :: Standardized Error Object Factory                       ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

function New-EXError {
    <#
    .SYNOPSIS
    Create a standardized EmptyX error object.
    .DESCRIPTION
    Factory function for creating consistent error objects with codes, messages,
    source tracking, and timestamps. These can be thrown or returned for handling.
    .PARAMETER Code
    A unique error code (e.g., EX_PATH_NOT_FOUND, EX_API_TIMEOUT).
    .PARAMETER Message
    Human-readable error description.
    .PARAMETER Source
    The function/module that generated the error.
    .PARAMETER InnerException
    Optional. The original exception if wrapping another error.
    .PARAMETER Data
    Optional. Additional context data as a hashtable.
    .EXAMPLE
    throw (New-EXError -Code "EX_CONFIG_MISSING" -Message "Config file not found" -Source "Get-EXConfig")
    .EXAMPLE
    $err = New-EXError -Code "EX_DOWNLOAD_FAILED" -Message "File unavailable" -Source "Get-Media" -Data @{ Url = $url }
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Code,

        [Parameter(Mandatory = $true, Position = 1)]
        [string]$Message,

        [Parameter()]
        [string]$Source = "EmptyX",

        [Parameter()]
        [System.Exception]$InnerException,

        [Parameter()]
        [hashtable]$Data
    )

    $ErrorObject = [PSCustomObject]@{
        PSTypeName     = 'EmptyX.Error'
        Code           = $Code
        Message        = $Message
        Source         = $Source
        Timestamp      = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        InnerException = $InnerException
        Data           = $Data
    }

    # Add a ToString method for easy display
    $ErrorObject | Add-Member -MemberType ScriptMethod -Name ToString -Value {
        return "[$($this.Code)] $($this.Message) (Source: $($this.Source))"
    } -Force

    # Log the error automatically
    Write-EXLog -Message "[$Code] $Message" -Level Error -Source $Source

    return $ErrorObject
}

function Test-EXError {
    <#
    .SYNOPSIS
    Check if an object is an EmptyX.Error.
    .PARAMETER Object
    The object to test.
    .EXAMPLE
    if (Test-EXError $result) { Write-Host "It's an error!" }
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [object]$Object
    )

    return ($Object.PSObject.TypeNames -contains 'EmptyX.Error')
}

function Format-EXError {
    <#
    .SYNOPSIS
    Format an EXError for display.
    .PARAMETER Error
    The EXError object to format.
    .PARAMETER Detailed
    If set, includes timestamp, source, and inner exception details.
    .EXAMPLE
    Format-EXError $err -Detailed
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [Alias('Error')]
        [PSCustomObject]$ErrorObject,

        [Parameter()]
        [switch]$Detailed
    )

    if (-not (Test-EXError $ErrorObject)) {
        Write-Warning "Object is not an EmptyX.Error"
        return
    }

    
    if (Get-Command "Invoke-EXVS" -ErrorAction SilentlyContinue) {
        $Title = "❌ ERROR: $($ErrorObject.Code)"
        $Content = $ErrorObject.Message
        
        if ($Detailed) {
            $Content += "`n`n[dim]Source:[/] $($ErrorObject.Source)`n[dim]Time:[/] $($ErrorObject.Timestamp)"
            if ($ErrorObject.InnerException) {
                $Content += "`n[dim]Inner:[/] $($ErrorObject.InnerException.Message)"
            }
        }
        
        Invoke-EXVS -Mode panel -Payload @{
            title   = $Title
            content = $Content
            color   = "red"
        }
    }
    else {
        # Fallback to ASCII box
        $Output = @"
╭─────────────────────────────────────────────────────────────╮
│ ❌ ERROR: $($ErrorObject.Code.PadRight(45))│
├─────────────────────────────────────────────────────────────┤
│ $($ErrorObject.Message.PadRight(59))│
"@

        if ($Detailed) {
            $Output += @"

├─────────────────────────────────────────────────────────────┤
│ Source: $($ErrorObject.Source.PadRight(51))│
│ Time:   $($ErrorObject.Timestamp.PadRight(51))│
"@
            if ($ErrorObject.InnerException) {
                $Output += @"

│ Inner:  $($ErrorObject.InnerException.Message.Substring(0, [Math]::Min(51, $ErrorObject.InnerException.Message.Length)).PadRight(51))│
"@
            }
        }

        $Output += @"

╰─────────────────────────────────────────────────────────────╯
"@
        Write-Host $Output -ForegroundColor Red
    }

}
