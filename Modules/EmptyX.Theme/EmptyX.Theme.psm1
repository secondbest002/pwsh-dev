# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  EMPTYX THEME :: EXVS (EmptyX Visual System) v3.0                            ║
# ║  Powered by Python Rich. Smart Rendering + Analytics + Dashboards.           ║
# ║  Phase 1: Quick Wins (Rules, Enhanced Spinners, Color Validation)            ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [1] INITIALIZATION
# ------------------------------------------------------------------------------
# A. OH MY POSH (Deprecated / Starship Active)
# [Legacy OMP logic removed as per user request]

# B. PYTHON BRIDGE
$RichRenderPath = Join-Path $PSScriptRoot "Private\EXVS.py"

# C. GLYPH SYSTEM
$GlyphsPath = Join-Path $PSScriptRoot "Private\NerdIcon.ps1"
if (Test-Path $GlyphsPath) {
    . $GlyphsPath
}

# D. HELPERS
$HelpersPath = Join-Path $PSScriptRoot "Private\Helpers.ps1"
if (Test-Path $HelpersPath) {
    . $HelpersPath
}

# E. PALETTES (Theme Registry)
$PalettesPath = Join-Path $PSScriptRoot "Private\Palettes.ps1"
if (Test-Path $PalettesPath) {
    . $PalettesPath
}

# [2] CORE BRIDGING FUNCTION
# ------------------------------------------------------------------------------
function Get-SerenePalette {
    <#
    .SYNOPSIS
    Returns the semantic color palette for the current theme.
    
    .DESCRIPTION
    Returns the active color palette from the palette registry.
    Use Set-SerenePalette to change themes.
    #>
    [CmdletBinding()]
    param()
    
    $Theme = $Script:EXPaletteTheme
    if (-not $Theme) { $Theme = "Serene" }
    
    if ($Script:EXPaletteRegistry -and $Script:EXPaletteRegistry.ContainsKey($Theme)) {
        return $Script:EXPaletteRegistry[$Theme]
    }
    
    # Fallback to Serene defaults
    return @{
        primary   = "#7c9cb4"
        secondary = "#b8a9c9"
        accent    = "#88c0d0"
        success   = "#a3be8c"
        warning   = "#ebcb8b"
        error     = "#bf616a"
        text      = "#d8dee9"
        muted     = "#4c566a"
    }
}

function Invoke-EXVS {
    param(
        [string]$Mode = "smart",
        [object]$Payload
    )
    
    if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
        Write-Warning "Python not found. EXVS rendering disabled."
        return
    }
    
    $Envelope = @{
        theme = Get-SerenePalette
        data  = $Payload
    }

    try {
        $Json = $Envelope | ConvertTo-Json -Depth 10 -Compress
        $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Json)
        $B64 = [Convert]::ToBase64String($Bytes)
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        & python "$RichRenderPath" $Mode $B64
    }
    catch {
        Write-Error "EXVS Rendering Failed: $_"
    }
}

Set-Alias -Name Invoke-RichRender -Value Invoke-EXVS

# [2.5] GET-EXVSVERSION (Version Info) - PHASE 6
# ------------------------------------------------------------------------------
function Get-EXVSVersion {
    <#
    .SYNOPSIS
    Returns EXVS version information.
    
    .DESCRIPTION
    Displays the current EXVS version, feature list, and available themes.
    
    .PARAMETER Detailed
    If specified, shows detailed feature list.
    
    .EXAMPLE
    Get-EXVSVersion
    
    .EXAMPLE
    Get-EXVSVersion -Detailed
    #>
    [CmdletBinding()]
    param(
        [switch]$Detailed
    )
    
    $Version = "3.0.0"
    
    $Info = [PSCustomObject]@{
        Version        = $Version
        Engine         = "EXVS (EmptyX Visual System)"
        Backend        = "Python Rich"
        Features       = @(
            "Display: Table, Panel, Tree, Columns, Syntax"
            "Analytics: Chart, Breakdown, Dashboard"
            "Interactive: Prompt, Confirm, Select"
            "Diff: Diff, Compare"
            "Live: Live, Stream, Status"
            "Synergy: Wizard, Review"
            "Animation: Spinner, Progress"
            "Export: Screenshot (SVG/HTML)"
        )
        Themes         = @("Serene", "Nord", "Dracula", "Monokai")
        TotalFunctions = 26
    }
    
    if ($Detailed) {
        Write-SereneRule -Label "EXVS $Version" -Style "accent"
        Write-Host ""
        Write-SereneStatus -Message "EmptyX Visual System" -Status "success" -Detail "Powered by Python Rich"
        Write-Host ""
        
        Write-SereneLog -Message "Features:" -Style "Info"
        foreach ($Feature in $Info.Features) {
            Write-Host "  • $Feature" -ForegroundColor DarkGray
        }
        Write-Host ""
        
        Write-SereneLog -Message "Available Themes: $($Info.Themes -join ', ')" -Style "Info"
        Write-SereneLog -Message "Total Exported Functions: $($Info.TotalFunctions)" -Style "Info"
        Write-Host ""
    }
    else {
        return $Info
    }
}

# [2.6] GET-EXVSTHEMES (Available Themes) - PHASE 6
# ------------------------------------------------------------------------------
function Get-EXVSThemes {
    <#
    .SYNOPSIS
    Lists available EXVS theme palettes.
    
    .DESCRIPTION
    Returns a list of built-in theme palettes that can be used with Set-SerenePalette.
    
    .EXAMPLE
    Get-EXVSThemes
    #>
    [CmdletBinding()]
    param()
    
    return @(
        [PSCustomObject]@{ Name = "Serene"; Description = "Calm blues and greens (default)" }
        [PSCustomObject]@{ Name = "Nord"; Description = "Arctic, north-bluish color palette" }
        [PSCustomObject]@{ Name = "Dracula"; Description = "Dark purple theme" }
        [PSCustomObject]@{ Name = "Monokai"; Description = "Classic code editor theme" }
    )
}

# [3] WRITE-SERENELOG (Native Fast Path)
# ------------------------------------------------------------------------------
function Write-SereneLog {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("Info", "Success", "Warning", "Error", "Muted", "Custom")]
        [string]$Style = "Info",
        
        [Parameter(Position = 2)]
        [string]$Icon,
        
        [Parameter()]
        [string]$Color,
        
        [Parameter()]
        [ValidateRange(0, 5)]
        [int]$Indent = 0
    )
    
    $StylePresets = @{
        Info    = @{ Icon = (Get-EXGlyph "Info"); Color = "Cyan" }
        Success = @{ Icon = (Get-EXGlyph "Success"); Color = "Green" }
        Warning = @{ Icon = (Get-EXGlyph "Warning"); Color = "Yellow" }
        Error   = @{ Icon = (Get-EXGlyph "Error"); Color = "Red" }
        Muted   = @{ Icon = ""; Color = "DarkGray" }
        Custom  = @{ Icon = (Get-EXGlyph "Custom"); Color = "Cyan" }
    }
    
    $Preset = $StylePresets[$Style]
    $UseIcon = if ($Icon) { $Icon } else { $Preset.Icon }
    $UseColor = if ($Color) { $Color } else { $Preset.Color }
    $IndentStr = "   " + ("  " * $Indent)
    
    Write-Host "$IndentStr$UseIcon  $Message" -ForegroundColor $UseColor
}

# [3.5] WRITE-SERENERULE (Horizontal Divider) - PHASE 1 QUICK WIN
# ------------------------------------------------------------------------------
function Write-SereneRule {
    <#
    .SYNOPSIS
    Renders a horizontal divider/rule with optional label.
    
    .DESCRIPTION
    Creates a visual separator in the terminal output. Can include a centered
    title/label and uses the Serene color palette. Perfect for separating
    sections of output.
    
    .PARAMETER Label
    Optional text to display in the center of the rule.
    
    .PARAMETER Style
    Color style from Serene palette: muted (default), accent, primary, success, warning, error.
    
    .PARAMETER Align
    Text alignment: left, center (default), right.
    
    .PARAMETER Icon
    Optional NerdFont icon to prepend to the label.
    
    .EXAMPLE
    Write-SereneRule
    # Renders a simple horizontal line
    
    .EXAMPLE
    Write-SereneRule -Label "Configuration"
    # Renders: ──────────── 󰇜 Configuration ────────────
    
    .EXAMPLE
    Write-SereneRule -Label "Warning" -Style "warning" -Icon "󰀦"
    # Renders: ──────────── 󰀦 Warning ──────────── (in warning color)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Label,
        
        [Parameter()]
        [ValidateSet("muted", "accent", "primary", "secondary", "success", "warning", "error", "text")]
        [string]$Style = "muted",
        
        [Parameter()]
        [ValidateSet("left", "center", "right")]
        [string]$Align = "center",
        
        [Parameter()]
        [string]$Icon
    )
    
    $Payload = @{
        label = $Label
        style = $Style
        align = $Align
    }
    
    if ($Icon) {
        $Payload["icon"] = $Icon
    }
    
    Invoke-EXVS -Mode rule -Payload $Payload
}

# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  PHASE 2: INTERACTIVE CORE                                                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [3.6] READ-SERENEINPUT (Text Input with Validation)
# ------------------------------------------------------------------------------
function Read-SereneInput {
    <#
    .SYNOPSIS
    Prompts user for text input with optional validation.
    
    .DESCRIPTION
    Renders a beautiful text input prompt using EXVS/Rich. Supports
    input validation, password masking, and default values.
    
    .PARAMETER Message
    The prompt message to display.
    
    .PARAMETER Default
    Default value if user just presses Enter.
    
    .PARAMETER Password
    If specified, input is hidden (for passwords/secrets).
    
    .PARAMETER Validate
    Validation type: 'nonempty', 'email', 'number', or leave empty for no validation.
    
    .EXAMPLE
    $name = Read-SereneInput -Message "Enter your name"
    
    .EXAMPLE
    $email = Read-SereneInput -Message "Email address" -Validate "email"
    
    .EXAMPLE
    $token = Read-SereneInput -Message "API Token" -Password
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [string]$Default,
        
        [Parameter()]
        [switch]$Password,
        
        [Parameter()]
        [ValidateSet("nonempty", "email", "number", "")]
        [string]$Validate
    )
    
    $Payload = @{
        message  = $Message
        default  = $Default
        password = $Password.IsPresent
    }
    
    if ($Validate) {
        $Payload["validate"] = $Validate
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" prompt (
        [Convert]::ToBase64String(
            [System.Text.Encoding]::UTF8.GetBytes(
                ($Payload | ConvertTo-Json -Depth 5 -Compress)
            )
        )
    )
    
    # Extract result from __EXVS_RESULT__ line
    $ResultLine = $Output | Where-Object { $_ -match "^__EXVS_RESULT__:" }
    if ($ResultLine) {
        return ($ResultLine -replace "^__EXVS_RESULT__:", "")
    }
    
    return $null
}

# [3.7] READ-SERENECONFIRM (Y/N Confirmation)
# ------------------------------------------------------------------------------
function Read-SereneConfirm {
    <#
    .SYNOPSIS
    Prompts user for Yes/No confirmation.
    
    .DESCRIPTION
    Renders a beautiful Y/N prompt using EXVS/Rich. Returns $true or $false.
    
    .PARAMETER Message
    The question to ask.
    
    .PARAMETER Default
    Default value if user just presses Enter. Defaults to $true (Yes).
    
    .EXAMPLE
    if (Read-SereneConfirm -Message "Continue with installation?") {
        # Proceed
    }
    
    .EXAMPLE
    $confirmed = Read-SereneConfirm -Message "Delete all files?" -Default $false
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [bool]$Default = $true
    )
    
    $Payload = @{
        message = $Message
        default = $Default
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" confirm (
        [Convert]::ToBase64String(
            [System.Text.Encoding]::UTF8.GetBytes(
                ($Payload | ConvertTo-Json -Depth 5 -Compress)
            )
        )
    )
    
    # Extract result from __EXVS_RESULT__ line
    $ResultLine = $Output | Where-Object { $_ -match "^__EXVS_RESULT__:" }
    if ($ResultLine) {
        $Value = ($ResultLine -replace "^__EXVS_RESULT__:", "").Trim()
        return $Value -eq "True"
    }
    
    return $false
}

# [3.8] READ-SERENECHOICE (Selection from List)
# ------------------------------------------------------------------------------
function Read-SereneChoice {
    <#
    .SYNOPSIS
    Prompts user to select from a list of choices.
    
    .DESCRIPTION
    Renders a numbered list of choices using EXVS/Rich. User enters a number
    to select. Supports simple string lists or complex label/value pairs.
    
    .PARAMETER Message
    The prompt message.
    
    .PARAMETER Choices
    Array of choices. Can be strings or hashtables with 'label' and 'value' keys.
    
    .PARAMETER Default
    Default choice value (will be pre-selected).
    
    .EXAMPLE
    $env = Read-SereneChoice -Message "Select environment" -Choices @("dev", "staging", "prod")
    
    .EXAMPLE
    $option = Read-SereneChoice -Message "Select action" -Choices @(
        @{label = "Create new"; value = "create"},
        @{label = "Update existing"; value = "update"},
        @{label = "Delete"; value = "delete"}
    ) -Default "create"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Mandatory = $true, Position = 1)]
        [array]$Choices,
        
        [Parameter()]
        [string]$Default
    )
    
    $Payload = @{
        message = $Message
        choices = $Choices
    }
    
    if ($Default) {
        $Payload["default"] = $Default
    }
    
    # Capture output from Python
    $Output = & python "$RichRenderPath" select (
        [Convert]::ToBase64String(
            [System.Text.Encoding]::UTF8.GetBytes(
                ($Payload | ConvertTo-Json -Depth 5 -Compress)
            )
        )
    )
    
    # Extract result from __EXVS_RESULT__ line
    $ResultLine = $Output | Where-Object { $_ -match "^__EXVS_RESULT__:" }
    if ($ResultLine) {
        return ($ResultLine -replace "^__EXVS_RESULT__:", "")
    }
    
    return $null
}

# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  PHASE 3: DIFF & REVIEW                                                      ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [3.9] WRITE-SERENEDIFF (Git-style Diff)
# ------------------------------------------------------------------------------
function Write-SereneDiff {
    <#
    .SYNOPSIS
    Renders a diff with git-style +/- coloring.
    
    .PARAMETER Diff
    Raw diff text in unified diff format.
    
    .PARAMETER Old
    Original text (to generate diff from).
    
    .PARAMETER New
    Modified text (to generate diff from).
    
    .PARAMETER Title
    Title for the diff panel.
    
    .EXAMPLE
    Write-SereneDiff -Old "hello world" -New "hello universe" -Title "Config Change"
    
    .EXAMPLE
    git diff HEAD~1 | Write-SereneDiff
    #>
    [CmdletBinding(DefaultParameterSetName = "DiffText")]
    param(
        [Parameter(ParameterSetName = "DiffText", Position = 0, ValueFromPipeline)]
        [string]$Diff,
        
        [Parameter(ParameterSetName = "Compare", Mandatory)]
        [string]$Old,
        
        [Parameter(ParameterSetName = "Compare", Mandatory)]
        [string]$New,
        
        [Parameter()]
        [string]$Title = "Diff"
    )
    
    $Payload = @{ title = $Title }
    
    if ($PSCmdlet.ParameterSetName -eq "Compare") {
        $Payload["old"] = $Old
        $Payload["new"] = $New
    }
    else {
        $Payload["diff"] = $Diff
    }
    
    Invoke-EXVS -Mode diff -Payload $Payload
}

# [3.10] WRITE-SERENECOMPARE (Side-by-Side)
# ------------------------------------------------------------------------------
function Write-SereneCompare {
    <#
    .SYNOPSIS
    Renders a side-by-side comparison of two texts.
    
    .PARAMETER Left
    Left side text (original/before).
    
    .PARAMETER Right
    Right side text (modified/after).
    
    .PARAMETER LeftTitle
    Title for left panel.
    
    .PARAMETER RightTitle
    Title for right panel.
    
    .PARAMETER Language
    Syntax highlighting language.
    
    .EXAMPLE
    Write-SereneCompare -Left $oldCode -Right $newCode -Language "powershell"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Left,
        
        [Parameter(Mandatory, Position = 1)]
        [string]$Right,
        
        [Parameter()]
        [string]$LeftTitle = "Original",
        
        [Parameter()]
        [string]$RightTitle = "Modified",
        
        [Parameter()]
        [string]$Language = "text"
    )
    
    $Payload = @{
        left        = $Left
        right       = $Right
        left_title  = $LeftTitle
        right_title = $RightTitle
        language    = $Language
    }
    
    Invoke-EXVS -Mode compare -Payload $Payload
}

# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  PHASE 4: LIVE RENDERING                                                     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [3.11] WRITE-SERENELIVE (Live Dashboard)
# ------------------------------------------------------------------------------
function Write-SereneLive {
    <#
    .SYNOPSIS
    Renders a live-updating display.
    
    .PARAMETER Content
    Hashtable of content to render (any EXVS mode).
    
    .PARAMETER Mode
    EXVS render mode (table, panel, chart, etc.).
    
    .PARAMETER Duration
    How long to display in seconds.
    
    .EXAMPLE
    Write-SereneLive -Content @{title="Stats"; breakdown=@(@{label="CPU";value=45;total=100})} -Mode breakdown -Duration 3
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [hashtable]$Content,
        
        [Parameter()]
        [string]$Mode = "auto",
        
        [Parameter()]
        [double]$Duration = 2.0,
        
        [Parameter()]
        [int]$RefreshRate = 4
    )
    
    $Payload = @{
        content      = $Content
        mode         = $Mode
        duration     = $Duration
        refresh_rate = $RefreshRate
    }
    
    Invoke-EXVS -Mode live -Payload $Payload
}

# [3.12] WRITE-SERENESTREAM (Token Streaming)
# ------------------------------------------------------------------------------
function Write-SereneStream {
    <#
    .SYNOPSIS
    Streams text character by character (AI-style output).
    
    .PARAMETER Text
    Text to stream.
    
    .PARAMETER Delay
    Delay between characters in seconds.
    
    .PARAMETER Style
    Text color style.
    
    .EXAMPLE
    Write-SereneStream -Text "Hello, I am an AI assistant..." -Delay 0.03
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Text,
        
        [Parameter()]
        [double]$Delay = 0.02,
        
        [Parameter()]
        [ValidateSet("text", "accent", "primary", "success", "warning", "muted")]
        [string]$Style = "text"
    )
    
    $Payload = @{
        text  = $Text
        delay = $Delay
        style = $Style
    }
    
    Invoke-EXVS -Mode stream -Payload $Payload
}

# [3.13] WRITE-SERENESTATUS (Status Bar)
# ------------------------------------------------------------------------------
function Write-SereneStatus {
    <#
    .SYNOPSIS
    Renders a status line with icon.
    
    .PARAMETER Message
    Status message.
    
    .PARAMETER Status
    Status type: info, success, warning, error, loading.
    
    .PARAMETER Detail
    Optional detail text.
    
    .EXAMPLE
    Write-SereneStatus -Message "Processing files..." -Status "loading" -Detail "42 remaining"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("info", "success", "warning", "error", "loading")]
        [string]$Status = "info",
        
        [Parameter()]
        [string]$Detail
    )
    
    $Payload = @{
        message = $Message
        status  = $Status
    }
    
    if ($Detail) {
        $Payload["detail"] = $Detail
    }
    
    Invoke-EXVS -Mode status -Payload $Payload
}

# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  PHASE 5: SYNERGY FEATURES                                                   ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [3.14] WRITE-SERENEWIZARD (Setup Wizard)
# ------------------------------------------------------------------------------
function Write-SereneWizard {
    <#
    .SYNOPSIS
    Runs a multi-step setup wizard with prompts.
    
    .DESCRIPTION
    Combines interactive prompts into a wizard flow. Returns a hashtable
    of all collected values.
    
    .PARAMETER Title
    Wizard title.
    
    .PARAMETER Steps
    Array of step definitions. Each step is a hashtable with:
    - name: Key for the result
    - message: Prompt message
    - type: 'input', 'confirm', 'select'
    - choices: (for select) array of choices
    - default: default value
    - validate: (for input) validation type
    
    .EXAMPLE
    $result = Write-SereneWizard -Title "Project Setup" -Steps @(
        @{name="name"; message="Project name"; type="input"; validate="nonempty"},
        @{name="type"; message="Project type"; type="select"; choices=@("Module","Script")},
        @{name="tests"; message="Include tests?"; type="confirm"; default=$true}
    )
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Title,
        
        [Parameter(Mandatory, Position = 1)]
        [array]$Steps
    )
    
    # Show wizard header
    Write-SereneRule -Label $Title -Style "accent"
    Write-Host ""
    
    $Results = @{}
    $StepNum = 0
    
    foreach ($Step in $Steps) {
        $StepNum++
        $StepName = $Step.name
        $StepMessage = "[$StepNum/$($Steps.Count)] $($Step.message)"
        
        switch ($Step.type) {
            "input" {
                $Params = @{ Message = $StepMessage }
                if ($Step.default) { $Params["Default"] = $Step.default }
                if ($Step.validate) { $Params["Validate"] = $Step.validate }
                if ($Step.password) { $Params["Password"] = $true }
                $Results[$StepName] = Read-SereneInput @Params
            }
            "confirm" {
                $Default = if ($null -ne $Step.default) { $Step.default } else { $true }
                $Results[$StepName] = Read-SereneConfirm -Message $StepMessage -Default $Default
            }
            "select" {
                $Params = @{ Message = $StepMessage; Choices = $Step.choices }
                if ($Step.default) { $Params["Default"] = $Step.default }
                $Results[$StepName] = Read-SereneChoice @Params
            }
        }
        
        Write-Host ""
    }
    
    # Show completion
    Write-SereneRule -Label "Complete" -Style "success"
    
    return $Results
}

# [3.15] WRITE-SERENEREVIEW (Diff + Confirm)
# ------------------------------------------------------------------------------
function Write-SereneReview {
    <#
    .SYNOPSIS
    Shows a diff and asks for confirmation to apply.
    
    .DESCRIPTION
    Combines diff visualization with confirmation prompt. Returns
    $true if user confirms, $false otherwise.
    
    .PARAMETER Old
    Original content.
    
    .PARAMETER New
    New/modified content.
    
    .PARAMETER Title
    Review title.
    
    .PARAMETER ApplyMessage
    Confirmation message.
    
    .EXAMPLE
    if (Write-SereneReview -Old $oldConfig -New $newConfig -Title "Config Changes") {
        Set-Content $configPath $newConfig
    }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Old,
        
        [Parameter(Mandatory, Position = 1)]
        [string]$New,
        
        [Parameter()]
        [string]$Title = "Review Changes",
        
        [Parameter()]
        [string]$ApplyMessage = "Apply these changes?"
    )
    
    # Show the diff
    Write-SereneDiff -Old $Old -New $New -Title $Title
    
    Write-Host ""
    
    # Ask for confirmation
    return Read-SereneConfirm -Message $ApplyMessage
}

# [4] WRITE-SERENETABLE (Rich)
# ------------------------------------------------------------------------------
function Write-SereneTable {
    [CmdletBinding(DefaultParameterSetName = "Hashtable")]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Title,
        
        [Parameter(Mandatory = $true, ParameterSetName = "Hashtable")]
        [hashtable]$Data,

        [Parameter(Mandatory = $true, ParameterSetName = "ColumnsRows")]
        [object]$Columns,

        [Parameter(Mandatory = $true, ParameterSetName = "ColumnsRows")]
        [array]$Rows,

        [Parameter()]
        [string]$Style = "Rounded"
    )
    
    $Payload = @{
        title = $Title
        box   = $Style
    }
    
    if ($PSCmdlet.ParameterSetName -eq "Hashtable") {
        $Payload["columns"] = @(
            @{ header = "Key"; style = "cyan"; justify = "right"; no_wrap = $true },
            @{ header = "Value"; style = "white" }
        )
        $P_Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($Key in $Data.Keys) {
            $P_Rows.Add(@($Key, $Data[$Key]))
        }
        $Payload["rows"] = $P_Rows.ToArray()
    }
    elseif ($PSCmdlet.ParameterSetName -eq "ColumnsRows") {
        $P_Cols = [System.Collections.Generic.List[object]]::new()
        if ($Columns -is [hashtable]) {
            foreach ($Key in $Columns.Keys) {
                $P_Cols.Add(@{ header = $Key; style = "cyan" })
            }
        }
        elseif ($Columns -is [array]) {
            foreach ($Col in $Columns) {
                $P_Cols.Add(@{ header = $Col; style = "cyan" })
            }
        }
        $Payload["columns"] = $P_Cols.ToArray()
        
        $P_Rows = [System.Collections.Generic.List[object]]::new()
        foreach ($Row in $Rows) {
            $RowData = [System.Collections.Generic.List[string]]::new()
            if ($Row -is [array]) {
                $RowData.AddRange([string[]]$Row)
            }
            elseif ($Row -is [object] -or $Row -is [hashtable]) {
                foreach ($Col in $P_Cols) {
                    $Prop = $Col.header
                    if ($Row -is [hashtable]) {
                        $RowData.Add("$($Row[$Prop])")
                    }
                    else {
                        $RowData.Add("$($Row.$Prop)")
                    }
                }
            }
            $P_Rows.Add($RowData.ToArray())
        }
        $Payload["rows"] = $P_Rows.ToArray()
    }
    
    Invoke-EXVS -Mode table -Payload $Payload
}

# [5] WRITE-SERENEBOX (Rich Panel)
# ------------------------------------------------------------------------------
function Write-SereneBox {
    param(
        [string[]]$Content,
        [string]$Title,
        [string]$Subtitle,
        [string]$Icon,
        [string]$Style = "white"
    )
    
    $UseIcon = if ($Icon) { $Icon } else { "󰋼" }  # NerdFont panel icon
    
    if (-not $Content) { return }
    
    $Payload = @{
        content  = $Content
        title    = if ($Title) { "$UseIcon $Title" } else { $null }
        subtitle = $Subtitle
        style    = $Style
        expand   = $true  # Expand full width like SereneTable
        box      = "ROUNDED"
    }
    
    Invoke-EXVS -Mode panel -Payload $Payload
}

# [6] WRITE-SERENELIST (Rich Tree)
# ------------------------------------------------------------------------------
function Write-SereneList {
    param(
        [string]$Title,
        $Items,
        [string]$Icon
    )
    
    $UseIcon = if ($Icon) { $Icon } else { "󰙅" }  # NerdFont tree icon
    
    $Payload = @{
        label    = "$Title"
        icon     = $UseIcon
        children = Convert-EXVSTreeNode -InputData $Items
    }
    
    Invoke-EXVS -Mode tree -Payload $Payload
}

# [7] WRITE-SERENEHEADER (Rich Panel/Rule)
# ------------------------------------------------------------------------------
function Write-SereneHeader {
    param(
        [string]$Title,
        [string]$Subtitle,
        [string]$Icon,
        [string]$Style = "Default"
    )
    
    $UseIcon = if ($Icon) { $Icon } else { Get-EXGlyph "Sage" }
    
    $Payload = @{
        content = if ($Subtitle) { "[dim]$Subtitle[/dim]" } else { "" }
        title   = "$UseIcon $Title"
        box     = "HEAVY"
        expand  = $true
        style   = "cyan"
        padding = @(0, 1)
    }
    
    Invoke-EXVS -Mode panel -Payload $Payload
}

# [8] WRITE-SERENEMODELTABLE (Specialized)
# ------------------------------------------------------------------------------
function Write-SereneModelTable {
    param(
        [hashtable]$Models,
        [string]$CurrentModel,
        [string]$Title = "Available Models"
    )
    
    $RowList = [System.Collections.Generic.List[object]]::new()
    
    $Payload = @{
        title   = $Title
        box     = "DOUBLE_EDGE"
        columns = @(
            @{ header = "Category"; style = "magenta" },
            @{ header = "Alias"; style = "bold white" },
            @{ header = "Full Name"; style = "dim white" },
            @{ header = "Stats"; style = "cyan" }
        )
        rows    = $null
    }
    
    $Categories = $Models.Values | Select-Object -ExpandProperty Category -Unique | Sort-Object
    
    foreach ($Cat in $Categories) {
        $CategoryModels = $Models.GetEnumerator() | Where-Object { $_.Value.Category -eq $Cat }
        
        foreach ($Entry in $CategoryModels) {
            $Alias = $Entry.Key
            $Info = $Entry.Value
            $IsCurrent = $CurrentModel -eq $Info.FullName
            
            $SuccessIcon = Get-EXGlyph "Select"
            $RowMarker = if ($IsCurrent) { "[green]$SuccessIcon[/green] $Alias" } else { $Alias }
            $RPM = "RPM:$($Info.RPM)"
            
            $RowList.Add(@($Cat, $RowMarker, $Info.FullName, $RPM))
        }
    }
    
    $Payload["rows"] = $RowList.ToArray()
    Invoke-EXVS -Mode table -Payload $Payload
}

# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  PHASE 2: ANALYTICS & DASHBOARDS                                             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

# [9] WRITE-SERENECHART (Bar Chart)
# ------------------------------------------------------------------------------
function Write-SereneChart {
    <#
    .SYNOPSIS
    Renders a horizontal bar chart for categorical data.
    .PARAMETER Title
    Title of the chart.
    .PARAMETER Values
    Hashtable of Label -> Numeric Value pairs.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [hashtable]$Values
    )
    
    $Payload = @{
        title  = $Title
        values = $Values
    }
    
    Invoke-EXVS -Mode chart -Payload $Payload
}

# [10] WRITE-SERENEBREAKDOWN (Progress Bars)
# ------------------------------------------------------------------------------
function Write-SereneBreakdown {
    <#
    .SYNOPSIS
    Renders a percentage breakdown using progress bars.
    .PARAMETER Title
    Title of the breakdown.
    .PARAMETER Items
    Array of hashtables, each with: Label, Value, Total (optional, default 100), Color (optional: auto, low, medium, high).
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [array]$Items
    )
    
    $Payload = @{
        title     = $Title
        breakdown = $Items
    }
    
    Invoke-EXVS -Mode breakdown -Payload $Payload
}

# [11] WRITE-SERENEDASHBOARD (Multi-Widget)
# ------------------------------------------------------------------------------
function Write-SereneDashboard {
    <#
    .SYNOPSIS
    Renders multiple widgets in a structured layout.
    .PARAMETER Title
    Title of the dashboard.
    .PARAMETER Widgets
    Array of widget configurations. Each widget must have a "_type" key (table, panel, chart, breakdown).
    .PARAMETER Layout
    Layout mode: vertical (default), horizontal, grid (for 4 widgets).
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        
        [Parameter(Mandatory = $true)]
        [array]$Widgets,
        
        [ValidateSet("vertical", "horizontal", "grid")]
        [string]$Layout = "vertical"
    )
    
    $Payload = @{
        title   = $Title
        widgets = $Widgets
        layout  = $Layout
    }
    
    Invoke-EXVS -Mode dashboard -Payload $Payload
}

# [12] WRITE-SERENESPINNER (Animated Loader)
# ------------------------------------------------------------------------------
function Write-SereneSpinner {
    <#
    .SYNOPSIS
    Displays an animated spinner with a message.
    
    .DESCRIPTION
    Renders a spinning animation in the terminal while a task is in progress.
    Uses Python Rich for smooth, cross-platform animation.
    
    .PARAMETER Message
    The message to display next to the spinner.
    
    .PARAMETER Style
    Spinner animation style: dots, line, arrow, dots2, circle, bouncingBar, arc, toggle.
    
    .PARAMETER Duration
    How long to display the spinner (in seconds). For demos/testing.
    
    .EXAMPLE
    Write-SereneSpinner -Message "Loading data..." -Style "dots" -Duration 3
    
    .EXAMPLE
    Write-SereneSpinner -Message "Processing..." -Style "arrow"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Message,
        
        [Parameter(Position = 1)]
        [ValidateSet("dots", "dots2", "dots3", "line", "line2", "arrow", "arrow2", "circle", "arc", "bounce", "pulse", "aesthetic")]
        [string]$Style = "dots",
        
        [Parameter()]
        [double]$Duration = 2.0
    )
    
    $Payload = @{
        message  = $Message
        style    = $Style
        duration = $Duration
    }
    
    Invoke-EXVS -Mode spinner -Payload $Payload
}

# [13] WRITE-SERENEPROGRESS (Progress Bar)
# ------------------------------------------------------------------------------
function Write-SereneProgress {
    <#
    .SYNOPSIS
    Displays a progress bar with percentage and optional ETA.
    
    .DESCRIPTION
    Renders a rich progress bar in the terminal. Supports static display or
    animated progression for demos.
    
    .PARAMETER Current
    Current progress value.
    
    .PARAMETER Total
    Total value (100% completion).
    
    .PARAMETER Label
    Label displayed next to the progress bar.
    
    .PARAMETER Color
    Bar color: accent, success, warning, primary, or auto (based on percentage).
    
    .PARAMETER ShowETA
    Whether to show estimated time remaining.
    
    .PARAMETER Duration
    For animated demos - time in seconds to animate from 0 to Total.
    
    .EXAMPLE
    Write-SereneProgress -Current 50 -Total 100 -Label "Downloading..."
    
    .EXAMPLE
    Write-SereneProgress -Total 100 -Label "Processing" -Duration 3 -Color "auto"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [int]$Current = 0,
        
        [Parameter(Position = 1)]
        [int]$Total = 100,
        
        [Parameter()]
        [string]$Label = "Progress",
        
        [Parameter()]
        [ValidateSet("accent", "success", "warning", "primary", "auto")]
        [string]$Color = "accent",
        
        [Parameter()]
        [switch]$ShowETA,
        
        [Parameter()]
        [double]$Duration = 0
    )
    
    $Payload = @{
        current  = $Current
        total    = $Total
        label    = $Label
        color    = $Color
        eta      = $ShowETA.IsPresent
        duration = $Duration
    }
    
    Invoke-EXVS -Mode progress -Payload $Payload
}

# [14] EXPORT-EXVSSCREENSHOT (Terminal Capture)
# ------------------------------------------------------------------------------
function Export-EXVSScreenshot {
    <#
    .SYNOPSIS
    Exports EXVS content to SVG or HTML file.
    
    .DESCRIPTION
    Captures rendered Rich output and saves it as an image (SVG) or webpage (HTML).
    Perfect for documentation, sharing, or archiving terminal output.
    
    .PARAMETER Path
    Output file path. Extension determines format (.svg or .html).
    
    .PARAMETER Content
    Hashtable of content to render. Supports all EXVS modes (table, panel, chart, etc.).
    
    .PARAMETER ContentMode
    Explicit render mode: table, panel, tree, chart, breakdown, etc. Default is auto.
    
    .PARAMETER Title
    Title for the exported file (shown in SVG/HTML).
    
    .PARAMETER Width
    Console width for the export. Default is 100 characters.
    
    .EXAMPLE
    # Export a table to SVG
    Export-EXVSScreenshot -Path "report.svg" -Content @{
        title = "Module Status"
        columns = @("Module", "Status")
        rows = @(,@("EmptyX.Theme", "Active"))
    } -ContentMode "table"
    
    .EXAMPLE
    # Export to HTML
    Export-EXVSScreenshot -Path "dashboard.html" -Content @{
        title = "Progress"
        breakdown = @(@{label="CPU"; value=45; total=100})
    } -ContentMode "breakdown"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Path,
        
        [Parameter(Position = 1)]
        [hashtable]$Content,
        
        [Parameter()]
        [string]$ContentMode = "auto",
        
        [Parameter()]
        [string]$Title = "EmptyX Export",
        
        [Parameter()]
        [int]$Width = 100
    )
    
    $Payload = @{
        path         = $Path
        content      = $Content
        content_mode = $ContentMode
        title        = $Title
        width        = $Width
    }
    
    Invoke-EXVS -Mode export -Payload $Payload
}

Export-ModuleMember -Function *