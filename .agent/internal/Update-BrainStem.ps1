<#
.SYNOPSIS
    Generates a structured JSON manifest from the .agent directory.

.DESCRIPTION
    Scans the protocols and lessons directories, extracts metadata from markdown front-matter,
    and saves the result to brain_manifest.json.
#>

$AgentRoot = "$PSScriptRoot/.."
$ManifestPath = "$AgentRoot/brain_manifest.json"

function Get-FsMetadata {
    param([string]$FilePath)
    
    $Content = Get-Content $FilePath -Raw
    $Metadata = @{
        path = $FilePath.Replace("\", "/")
        id   = [System.IO.Path]::GetFileNameWithoutExtension($FilePath)
    }

    # Extract YAML-like frontmatter if present
    if ($Content -match "^---\s*\n(.*?)\n---\s*\n" ) {
        $RawYaml = $Matches[1]
        $RawYaml -split "\n" | ForEach-Object {
            if ($_ -match "^(.*?):\s*(.*)$") {
                $Key = $Matches[1].Trim()
                $Value = $Matches[2].Trim()
                $Metadata[$Key] = $Value
            }
        }
    }
    
    return $Metadata
}

$Manifest = @{
    version   = "1.0.0"
    updatedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss")
    protocols = @()
    lessons   = @()
}

# Scan Protocols
Get-ChildItem -Path "$AgentRoot/protocols" -Recurse -Filter "*.md" | ForEach-Object {
    $Manifest.protocols += Get-FsMetadata -FilePath $_.FullName
}

# Scan Lessons
Get-ChildItem -Path "$AgentRoot/lessons" -Recurse -Filter "*.md" | ForEach-Object {
    $Manifest.lessons += Get-FsMetadata -FilePath $_.FullName
}

$Manifest | ConvertTo-Json -Depth 10 | Out-File -FilePath $ManifestPath -Encoding utf8
Write-Host "Brain-Stem Manifest updated at: $ManifestPath" -ForegroundColor Cyan
