# Test-CortexActive.ps1
# Verifies AgentSDK Turn Counting and Context Injection

$originalInfo = $null
$agentDir = "d:\PowerShell\.agent"
$sdkPath = "$agentDir\sdk\AgentSDK.py"
$injectorPath = "$agentDir\models\context_injector.py"

function Write-Step { param($msg) Write-Host "`n=== $msg ===" -ForegroundColor Cyan }

try {
    Write-Step "1. Initializing Session"
    python $sdkPath session-start
    
    Write-Step "2. Simulating Fatigue (20 turns)"
    # We will manipulate the session file directly for speed or use a loop
    # Let's use the loop to verify log logic
    for ($i=0; $i -lt 21; $i++) {
        python -c "import sys; sys.path.append(r'$agentDir\sdk'); from AgentSDK import AgentSDK; print(AgentSDK().run_turn()['status'])" | Out-Null
    }
    
    Write-Step "3. Activating Workflow 'universal-reasoning'"
    python -c "import sys; sys.path.append(r'$agentDir\sdk'); from AgentSDK import AgentSDK; print(AgentSDK().workflow_activate('universal-reasoning'))"
    
    Write-Step "4. Testing Context Injection (Expect Fatigue + Workflow)"
    # Note: We need to make sure the injector uses the SAME session. 
    # AgentSDK uses 'current_session.json' so it should match.
    python $injectorPath --task-type debug --model gemini-3-flash
    
} catch {
    Write-Host "Error: $_" -ForegroundColor Red
}
