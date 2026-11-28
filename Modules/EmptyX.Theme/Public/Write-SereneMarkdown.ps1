function Write-SereneMarkdown {
    <#
    .SYNOPSIS
    Renders Markdown content or a .md file with Rich syntax highlighting and optional paging.

    .PARAMETER Content
    Raw Markdown string (supports pipeline input).

    .PARAMETER Path
    Path to a Markdown file to render.

    .PARAMETER Title
    Optional panel title wrapping the rendered Markdown.

    .PARAMETER CodeTheme
    Pygments code block theme (default: nord).

    .PARAMETER Pager
    Open output inside Rich's interactive pager for long documents.

    .EXAMPLE
    Write-SereneMarkdown -Path ".\Modules\EmptyX.Theme\README.md" -Title "EmptyX.Theme"
    #>
    [CmdletBinding(DefaultParameterSetName = "Content")]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ParameterSetName = "Content")]
        [string]$Content,

        [Parameter(Mandatory = $true, ParameterSetName = "Path")]
        [string]$Path,

        [Parameter()]
        [string]$Title,

        [Parameter()]
        [string]$CodeTheme = "nord",

        [Parameter()]
        [switch]$Pager
    )

    begin {
        $Lines = [System.Collections.Generic.List[string]]::new()
    }

    process {
        if ($PSCmdlet.ParameterSetName -eq "Content") {
            $Lines.Add($Content)
        }
    }

    end {
        if ($PSCmdlet.ParameterSetName -eq "Path") {
            $Resolved = Resolve-Path -LiteralPath $Path -ErrorAction Stop
            $MarkdownText = Get-Content -LiteralPath $Resolved.Path -Raw -Encoding UTF8
            $FinalTitle = if ($Title) { $Title } else { Split-Path -Leaf $Resolved.Path }
        }
        else {
            $MarkdownText = $Lines -join "`n"
            $FinalTitle = $Title
        }

        $Payload = @{
            content    = $MarkdownText
            code_theme = $CodeTheme
            pager      = $Pager.IsPresent
        }
        if ($FinalTitle) {
            $Payload["title"] = $FinalTitle
        }

        Invoke-EXVS -Mode markdown -Payload $Payload
    }
}
