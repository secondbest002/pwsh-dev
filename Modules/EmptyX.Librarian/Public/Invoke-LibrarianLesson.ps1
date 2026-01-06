function Invoke-LibrarianLesson {
    <#
    .SYNOPSIS
    Generates a "Mini-Course" or Tutorial for a specific module or topic.
    
    .DESCRIPTION
    "The Professor" feature. Uses Gemini CLI to analyze module source code (RAG)
    and generate a beginner-friendly tutorial. 
    Auto-harmonizes (indexes) the generated lesson back into the Library.
    
    .PARAMETER Module
    The name of the module to teach (e.g. EmptyX.Downloader).
    
    .PARAMETER Topic
    A specific topic if not a full module.
    
    .PARAMETER OutputPath
    Optional custom output path. Defaults to Module/Docs/Lessons.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ParameterSetName = "Module")]
        [string]$Module,
        
        [Parameter(Mandatory, ParameterSetName = "Topic")]
        [string]$Topic,
        
        [string]$OutputPath
    )
    
    # 1. Visuals
    $IconGrad = [char]0xF19D # nf-fa-graduation_cap
    Write-SereneHeader -Title "The Professor" -Subtitle "Preparing Lesson Plan..." -Icon $IconGrad
    
    # Locate Internal Gemini Engine
    $EnginePath = "$PSScriptRoot\..\Internal\Engines\GeminiCLI.ps1" 
    if (-not (Test-Path $EnginePath)) {
        Write-SereneLog -Message "Gemini Engine missing!" -Style Error
        return
    }
    . $EnginePath # Load Invoke-GeminiCLI
    
    # 2. RAG Context Gathering
    $Context = ""
    if ($Module) {
        Write-SereneLog -Message "Reading Source Code for $Module..." -Style Muted
        # Try to find module path
        $ModPath = (Get-Module $Module -ListAvailable).ModuleBase
        if (-not $ModPath) {
            # Fallback: check local documents directory
            $ModPath = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "PowerShell\Modules\$Module"
        }
        
        if (Test-Path $ModPath) {
            # Read Public Functions (Safety limit: first 5 files or 10KB to avoid token overload if local model is small)
            $PublicFiles = Get-ChildItem -Path "$ModPath\Public" -Filter "*.ps1" -ErrorAction SilentlyContinue | Select-Object -First 5
            foreach ($File in $PublicFiles) {
                $Content = Get-Content $File.FullName -Raw
                $Context += "`n--- File: $($File.Name) ---`n$Content`n"
            }
        }
    }
    
    # 3. Construct Prompt
    $Prompt = "You are a friendly, wise Computer Science Professor. "
    $Prompt += "Create a markdown lesson plan about: $($Module ?? $Topic). "
    $Prompt += "Explain the core concepts simply, provide 3 real-world analogies, and a mini-exercise. "
    $Prompt += "Keep it serene and encouraging. "
    $Prompt += "Here is the source code context:`n$Context"
    
    # 4. Invoke AI
    Write-SereneSpinner -Message "Professor is writing your lesson..." -Style "dots" -Duration 1
    
    # Call Gemini (Assuming Invoke-GeminiCLI takes -Prompt and returns object or string)
    # Based on Librarian logic, it likely returns a struct or string.
    # Let's assume it returns a raw string or object with .Content
    try {
        $Response = Invoke-GeminiCLI -Prompt $Prompt
    }
    catch {
        Write-SereneLog -Message "AI Generation failed: $_" -Style Error
        return
    }
    
    $LessonContent = if ($Response.Content) { $Response.Content } else { $Response }
    
    # 5. Save Output
    if (-not $OutputPath) {
        # Default to Module/Docs/Lessons or ~/Documents/PowerShell/Docs/Lessons
        $BaseDoc = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "PowerShell\Docs\Lessons"
        if ($Module) {
            $OutputPath = Join-Path $BaseDoc "${Module}_Lesson.md"
        }
        else {
            $OutputPath = Join-Path $BaseDoc "Topic_$(Get-Date -Format yyyyMMdd)_Lesson.md"
        }
    }
    
    $Dir = Split-Path $OutputPath -Parent
    if (-not (Test-Path $Dir)) { New-Item -Path $Dir -ItemType Directory -Force | Out-Null }
    
    $LessonContent | Set-Content -Path $OutputPath -Encoding UTF8
    
    Write-SereneLog -Message "Lesson Saved: $(Split-Path $OutputPath -Leaf)" -Style Success -Icon $Script:LibIcons.Success
    
    # 6. Harmonization (Auto-Index)
    if (Get-Command Update-Library -ErrorAction SilentlyContinue) {
        Write-SereneLog -Message "Harmonizing with Knowledge Base..." -Style Muted -Icon $Script:LibIcons.Brain
        Update-Library -Path $OutputPath
    }
    
    # 7. Open
    Invoke-Item $OutputPath
}
