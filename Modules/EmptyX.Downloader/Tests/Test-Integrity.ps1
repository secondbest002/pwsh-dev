# PSScriptAnalyzer Suppression: Test script uses Write-Host for feedback
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param([switch]$Verbose)

$ModulePath = Resolve-Path "$PSScriptRoot\.."
Write-Host "Verifying EmptyX.Downloader Integrity..." -ForegroundColor Cyan
Write-Host "Module Path: $ModulePath" -ForegroundColor Gray

try {
    Import-Module "$ModulePath\EmptyX.Downloader.psd1" -Force -Verbose:$Verbose
}
catch {
    Write-Error "CRITICAL: Failed to import module: $_"
}

# DIAGNOSTIC: Try manual load if missing
if (-not (Get-Command Sort-IGDownload -ErrorAction SilentlyContinue)) {
    Write-Host "Command missing. Attempting manual load of IGSorter.ps1..." -ForegroundColor Yellow
    $SorterPath = "$ModulePath\Private\Engines\Instagram\IGSorter.ps1"
    if (Test-Path $SorterPath) {
        try {
            . $SorterPath
            if (Get-Command Move-IGDownload -ErrorAction SilentlyContinue) {
                Write-Host "Manual load SUCCESS. The module loader loop is likely the culprit." -ForegroundColor Cyan
            }
            else {
                Write-Host "Manual load FAILED to define function. Check file content." -ForegroundColor Red
            }
        }
        catch {
            Write-Host "Manual load threw error: $_" -ForegroundColor Red
        }
    }
    else {
        Write-Host "File NOT FOUND at $SorterPath" -ForegroundColor Red
    }
}


$Commands = @('Move-IGDownload', 'Sort-IGDownload', 'Get-Instagram', 'Get-MissAV', 'Get-LeakGallery')
# Note: Get-IGSortReport is internal so Get-Command won't see it unless we look in module scope,
# but testing Sort-IGDownload is a good proxy for IGSorter.ps1 being loaded.

$Missing = 0

foreach ($Cmd in $Commands) {
    if (Get-Command $Cmd -ErrorAction SilentlyContinue) {
        Write-Host "[OK] $Cmd found." -ForegroundColor Green
    }
    else {
        Write-Host "[FAIL] $Cmd NOT found." -ForegroundColor Red
        $Missing++
    }
}

if ($Missing -eq 0) {
    Write-Host "Integrity passed. Module is healthy." -ForegroundColor Green
}
else {
    Write-Host "Integrity FAILED. $Missing commands missing." -ForegroundColor Red
    exit 1
}
