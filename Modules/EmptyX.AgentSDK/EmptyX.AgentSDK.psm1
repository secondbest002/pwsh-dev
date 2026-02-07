
# Get public and private function files
$publicFiles = Get-ChildItem -Path $PSScriptRoot\Public\*.ps1
$privateFiles = Get-ChildItem -Path $PSScriptRoot\Private\*.ps1

# Dot source private functions
foreach ($file in $privateFiles) {
    . $file.FullName
}

# Dot source public functions
foreach ($file in $publicFiles) {
    . $file.FullName
}

# Export functions
Export-ModuleMember -Function Start-AgentSession, Stop-AgentSession, Get-AgentContext
