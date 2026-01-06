# Standard Module Loader for EmptyX.Config
# Auto-loads all functions from Public and Private directories

$PublicPath = Join-Path $PSScriptRoot "Public"
$PrivatePath = Join-Path $PSScriptRoot "Private"

Get-ChildItem -Path $PublicPath, $PrivatePath -Filter *.ps1 -Recurse | ForEach-Object {
    Try {
        . $_.FullName
    }
    Catch {
        Write-Error "Failed to load script: $($_.FullName). Error: $($_.Exception.Message)"
    }
}
