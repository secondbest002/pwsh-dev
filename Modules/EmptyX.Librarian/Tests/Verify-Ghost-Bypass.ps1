$ErrorActionPreference = "Continue" 
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$here/../Internal/LibrarianGhost.ps1"

Write-Host "Verifying Redaction..."
$Res = Invoke-GhostRedaction -InputString "Bearer 12345"
if ($Res -like "*<REDACTED:Bearer Token>*") { 
    Write-Host "[PASS] Redaction Logic" -ForegroundColor Green 
}
else { 
    Write-Host "[FAIL] Redaction Logic: $Res" -ForegroundColor Red 
}

Write-Host "Verifying Buffer..."
$TestCmd = "Test-Ghost-Entry-$(Get-Random)"
Write-GhostBuffer -Command $TestCmd

# Wait a tic for file system
Start-Sleep -Milliseconds 100

$Content = Get-Content $Script:GhostBufferPath -Tail 5
if ($Content -match $TestCmd) { 
    Write-Host "[PASS] Buffer Write" -ForegroundColor Green 
}
else { 
    Write-Host "[FAIL] Buffer Write" -ForegroundColor Red 
}
