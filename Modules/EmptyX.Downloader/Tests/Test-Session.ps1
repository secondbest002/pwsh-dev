# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

$ModulePath = "C:\Users\firda\Documents\PowerShell\Modules\EmptyX.Downloader"
Remove-Module EmptyX.Downloader -ErrorAction SilentlyContinue
Import-Module $ModulePath -Force

Write-Host "Checking for [IGSessionManager] class (Internal)..."
$ClassExists = & (Get-Module EmptyX.Downloader) { [IGSessionManager]::IsInitialized -eq $false }
if ($ClassExists -eq $true) {
    Write-Host " FOUND (Internal)" -ForegroundColor Green
}
else {
    Write-Host " MISSING (Internal)" -ForegroundColor Red
}

& (Get-Module EmptyX.Downloader) {
    Write-Host "Initializing Session (Internal)..."
    [IGSessionManager]::Initialize($null)

    if ([IGSessionManager]::IsInitialized) {
        Write-Host "Session Initialized: YES" -ForegroundColor Green
    }
    else {
        Write-Host "Session Initialized: NO" -ForegroundColor Red
    }

    $Cookies = [IGSessionManager]::CookiesPath
    if ($Cookies) {
        Write-Host "Cookies Detected: $Cookies" -ForegroundColor Green
    }
    else {
        Write-Host "Cookies Detected: NO (This is expected if no file exists)" -ForegroundColor Yellow
    }
}
