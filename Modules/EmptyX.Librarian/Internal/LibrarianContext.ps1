function Get-LibrarianProjectContext {
    <#
    .SYNOPSIS
    Generates a context summary for the current Librarian project.
    
    .DESCRIPTION
    Scans the module's Public functions to provide a high-level overview
    of capabilities to the AI.
    #>
    [CmdletBinding()]
    param()
    
    $PublicPath = Join-Path $PSScriptRoot "..\..\Public"
    if (-not (Test-Path $PublicPath)) { return "" }
    
    $Context = @("PROJECT CONTEXT: EmptyX.Librarian Module")
    $Context += "Functions:"
    
    $Files = Get-ChildItem -Path $PublicPath -Filter "*.ps1"
    foreach ($File in $Files) {
        $Content = Get-Content $File.FullName -Raw
        # Simple extraction of Synopsis
        if ($Content -match '\.SYNOPSIS\s+(.*?)\.DESCRIPTION') {
            $Synopsis = $matches[1].Trim()
            $Context += "- $($File.BaseName): $Synopsis"
        }
        else {
            $Context += "- $($File.BaseName)"
        }
    }
    
    return $Context -join "`n"
}

function Get-LibrarianGhostContext {
    <#
    .SYNOPSIS
    Reads the recent Ghost Buffer for context injection.
    #>
    [CmdletBinding()]
    param(
        [int]$Lines = 20
    )

    $BufferPath = $Script:GhostBufferPath
    # If not defined, try to resolve from Config parent logic, or hardcode fallback
    if (-not $BufferPath) { 
        $BufferPath = Join-Path $HOME ".emptyx\librarian\ghost_buffer.jsonl"
    }

    if (-not (Test-Path $BufferPath)) { return $null }

    try {
        $Recent = Get-Content $BufferPath -Tail $Lines -ErrorAction SilentlyContinue
        if (-not $Recent) { return $null }

        $Context = @("RECENT TERMINAL HISTORY (Ghost Mode):")
        foreach ($Line in $Recent) {
            try {
                $Obj = $Line | ConvertFrom-Json
                # Compact format: [Context] Command
                $Context += "[$($Obj.timestamp)] [$($Obj.context)] $($Obj.command)"
            }
            catch {}
        }
        return ($Context -join "`n")
    }
    catch {
        return $null
    }
}
