
function Invoke-AgentSDK {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Command,

        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )

    # 1. Resolve SDK Path
    # Assumption: Module is installed in .../Modules/EmptyX.AgentSDK
    # SDK is in .../.agent/sdk/AgentSDK.py relative to the Documents root
    # We find the 'Documents' anchor by traveling up from the module path.
    
    $moduleRoot = $PSScriptRoot # Private
    
    # Try to find .agent root by traversing up
    $current = $moduleRoot
    $agentSdkPath = $null
    
    for ($i = 0; $i -lt 5; $i++) {
        $candidate = Join-Path $current ".agent\sdk\AgentSDK.py"
        if (Test-Path $candidate) {
            $agentSdkPath = $candidate
            break
        }
        $current = Split-Path $current -Parent
    }
    
    if (-not $agentSdkPath) {
        # Fallback to hardcoded user path if auto-discovery fails
        $agentSdkPath = "c:\Users\firda\Documents\PowerShell\.agent\sdk\AgentSDK.py"
        if (-not (Test-Path $agentSdkPath)) {
             Throw "CRITICAL: AgentSDK.py not found. expected at: $agentSdkPath"
        }
    }

    # 2. Prepare Environment
    # Force Python to use UTF-8 for IO to avoid charmap errors on Windows
    $env:PYTHONUTF8 = "1"
    
    # 3. Construct Command
    # We use a list for arguments to handle quoting automatically
    $pyArgs = @($agentSdkPath, $Command) + $Arguments
    
    try {
        # 4. Execute
        # 2>&1 redirects stderr to stdout so we capture everything
        $output = python $pyArgs 2>&1
        
        # 5. Check Exit Code & Output
        if ($LASTEXITCODE -ne 0) {
            # Python crashed or sys.exit(1)
            Throw "AgentSDK Execution Failed (Exit Code: $LASTEXITCODE). Output: $output"
        }
        
        # 6. Parse JSON
        # Output might contain noise if python printed warnings, so we try to find the last JSON blob?
        # Ideally AgentSDK.py only prints one JSON block at the end.
        try {
            # -join `n to handle multi-line output if any
            $jsonStr = $output -join "`n"
            $result = $jsonStr | ConvertFrom-Json
        }
        catch {
             Throw "Failed to parse AgentSDK JSON output. Raw output: $output"
        }
        
        # 7. Check Logic Success
        if (-not $result.success) {
            Throw "AgentSDK Logic Error: $($result.error)"
        }
        
        return $result
        
    }
    catch {
        # Re-throw with clear prefix
        Throw "Invoke-AgentSDK Error: $_"
    }
}
