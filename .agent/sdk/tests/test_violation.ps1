# Test file for Verb-Noun violation
function badName {
    Write-Host "Hello"
}

function Get-GoodName {
    param($Path)
    Get-Item $Path
}

function Grump-Data {
    # Invalid verb
}
