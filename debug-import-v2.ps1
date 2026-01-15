$ErrorActionPreference = "Stop"
try {
    $Root = "$PSScriptRoot/Modules/EmptyX.Downloader"
    Write-Host "Expected Root: $Root"
    
    $Psd1 = Join-Path $Root "EmptyX.Downloader.psd1"
    Write-Host "Target PSD1: $Psd1"
    
    if (-not (Test-Path $Psd1)) {
        Write-Error "PSD1 not found!"
    }
    
    Write-Host "Attempting Import..."
    Import-Module $Psd1 -Force -Verbose
    Write-Host "Import Success!"
}
catch {
    Write-Error "Import Failed: $_"
    Write-Error $_.ScriptStackTrace
}
