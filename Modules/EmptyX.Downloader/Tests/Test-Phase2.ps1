# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '')]
param()

$ModulePath = "C:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader"
Remove-Module EmptyX.Downloader -ErrorAction SilentlyContinue
Import-Module $ModulePath -Force

Write-Host "Testing Phrase 2: Stories Support"
# We define a function to mock Get-Command for instaloader so it thinks it's there
function Get-Command {
    param($Name)
    if ($Name -eq 'instaloader') { return $true }
    return Microsoft.PowerShell.Core\Get-Command @PSBoundParameters
}

# We can't easily mock Start-Process without Pester, so we will just observe the output.
# If Instaloader is not installed, the script will say "Instaloader not found" or fail in Start-Process.

Write-Host "Invoking ig for 'testuser' with -Stories..."
try {
    # Using specific error action to catch issues
    Get-Instagram "instagram.com/testuser" -Stories -Output "C:\Temp\IGTest" -ErrorAction Continue
}
catch {
    Write-Warning "Detailed Error: $_"
}
