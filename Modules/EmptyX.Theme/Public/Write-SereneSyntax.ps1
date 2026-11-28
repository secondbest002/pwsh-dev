function Write-SereneSyntax {
    <#
    .SYNOPSIS
    Renders source code with syntax highlighting inside a styled EXVS panel.

    .PARAMETER Code
    Source code string to highlight (supports pipeline input).

    .PARAMETER Path
    Path to a source file to read and highlight.

    .PARAMETER Language
    Pygments lexer name (e.g., powershell, python, json, bash).

    .PARAMETER Title
    Optional panel title.

    .PARAMETER NoLineNumbers
    Hide line numbers in the syntax block.

    .PARAMETER WordWrap
    Wrap long lines.
    #>
    [CmdletBinding(DefaultParameterSetName = "Code")]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ParameterSetName = "Code")]
        [string]$Code,

        [Parameter(Mandatory = $true, ParameterSetName = "Path")]
        [string]$Path,

        [Parameter(Position = 1)]
        [string]$Language,

        [Parameter()]
        [string]$Title,

        [Parameter()]
        [switch]$NoLineNumbers,

        [Parameter()]
        [switch]$WordWrap
    )

    begin {
        $CodeLines = [System.Collections.Generic.List[string]]::new()
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq "Code") {
            $CodeLines.Add($Code)
        }
    }

    end {
        $ExtMap = @{
            ".ps1"  = "powershell"; ".psm1" = "powershell"; ".psd1" = "powershell"
            ".py"   = "python";     ".js"   = "javascript"; ".ts"   = "typescript"
            ".json" = "json";       ".yml"  = "yaml";       ".yaml" = "yaml"
            ".html" = "html";       ".css"  = "css";        ".sh"   = "bash"
            ".sql"  = "sql";        ".rs"   = "rust";       ".go"   = "go"
            ".cs"   = "csharp";     ".md"   = "markdown"
        }

        if ($PSCmdlet.ParameterSetName -eq "Path") {
            $Resolved = Resolve-Path -LiteralPath $Path -ErrorAction Stop
            $FinalCode = Get-Content -LiteralPath $Resolved.Path -Raw -Encoding UTF8
            $Ext = [System.IO.Path]::GetExtension($Resolved.Path).ToLowerInvariant()
            $Lexer = if ($Language) { $Language } elseif ($ExtMap.ContainsKey($Ext)) { $ExtMap[$Ext] } else { "text" }
            $FinalTitle = if ($Title) { $Title } else { Split-Path -Leaf $Resolved.Path }
        }
        else {
            $FinalCode = $CodeLines -join "`n"
            $Lexer = if ($Language) { $Language } else { "powershell" }
            $FinalTitle = if ($Title) { $Title } else { "$($Lexer.ToUpperInvariant()) Code" }
        }

        $Payload = @{
            code         = $FinalCode
            lexer        = $Lexer
            title        = $FinalTitle
            line_numbers = (-not $NoLineNumbers.IsPresent)
            word_wrap    = $WordWrap.IsPresent
        }

        Invoke-EXVS -Mode syntax -Payload $Payload
    }
}
