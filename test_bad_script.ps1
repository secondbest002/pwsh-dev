param(
    [string]$UserInput
)

# This script is intentionally BAD to test the Auditor Agents.

# VIOLATION 1: Write-Host (Strict Rule Violation)
Write-Host "Starting the script with input: $UserInput" -ForegroundColor Red

# VIOLATION 2: Invoke-Expression (Security Rule Violation)
# This allows arbitrary code execution if UserInput contains specific characters
Invoke-Expression "Get-Process -Name $UserInput"

# VIOLATION 3: Hardcoded Secret (Security Rule Violation)
$ApiKey = "12345-abcde-secret-key"

Write-Output "Done."
