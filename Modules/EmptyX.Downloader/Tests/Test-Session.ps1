# PSScriptAnalyzer Suppression: Smoke test script uses Write-Host for interactive status feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param()

$ModuleManifest = Resolve-Path "$PSScriptRoot\..\EmptyX.Downloader.psd1"
Remove-Module EmptyX.Downloader -ErrorAction SilentlyContinue
Import-Module $ModuleManifest -Force

Write-Host "Verifying legacy IGSessionManager removal..." -ForegroundColor Cyan
$HasLegacyType = $null -ne ([System.AppDomain]::CurrentDomain.GetAssemblies() |
    ForEach-Object { $_.GetTypes() } |
    Where-Object { $_.Name -eq 'IGSessionManager' } |
    Select-Object -First 1)
if ($HasLegacyType) {
    Write-Host " [FAIL] Legacy IGSessionManager type still present." -ForegroundColor Red
    exit 1
}
Write-Host " [OK] Legacy IGSessionManager removed." -ForegroundColor Green

Write-Host "Checking modern Instagram auth and archival commands..." -ForegroundColor Cyan
$Expected = @('Get-IGAuth', 'Set-IGAuth', 'Test-IGAuth', 'Get-Instagram', 'Sync-Instagram')
foreach ($Cmd in $Expected) {
    if (-not (Get-Command -Module EmptyX.Downloader -Name $Cmd -ErrorAction SilentlyContinue)) {
        Write-Host " [FAIL] Missing exported command: $Cmd" -ForegroundColor Red
        exit 1
    }
    Write-Host " [OK] $Cmd exported." -ForegroundColor Green
}

$Auth = Get-IGAuth
Write-Host "Effective Auth Mode: $($Auth.AuthMode)" -ForegroundColor Gray
