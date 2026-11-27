# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  DLToolResolver.ps1 :: Centralized External Tool Resolution                  ║
# ║  Single source of truth for yt-dlp, gallery-dl, aria2c, ffmpeg discovery     ║
# ╚══════════════════════════════════════════════════════════════════════════════╝
#
# ARCHITECTURE:
# - 5-layer resolution chain: config → env → PATH → known paths → module mode
# - Script-level caching for performance
# - Structured return object with Path, Mode, Version, Source
#
# LESSONS APPLIED:
# - Lesson 018: CLI Wrapper Fragility - validate and provide fallback paths
# - Lesson 019: Provisioning Recipe - know where tools are installed

param()

# ─────────────────────────────────────────────────────────────────────────────
# CACHE: Script-level cache for resolved tools
# ─────────────────────────────────────────────────────────────────────────────
$Script:ToolCache = @{}

# ─────────────────────────────────────────────────────────────────────────────
# KNOWN INSTALL LOCATIONS (Windows)
# ─────────────────────────────────────────────────────────────────────────────
$Script:KnownPaths = @{
    "yt-dlp" = @(
        # Scoop installations
        "$env:USERPROFILE\scoop\shims\yt-dlp.exe",
        "$env:USERPROFILE\scoop\apps\yt-dlp\current\yt-dlp.exe",
        # pip Scripts (Scoop Python)
        "$env:USERPROFILE\scoop\apps\python\current\Scripts\yt-dlp.exe",
        # pip Scripts (Standard Python)
        "$env:APPDATA\Python\Python*\Scripts\yt-dlp.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python*\Scripts\yt-dlp.exe",
        # Chocolatey
        "$env:ChocolateyInstall\bin\yt-dlp.exe"
    )
    "gallery-dl" = @(
        "$env:USERPROFILE\scoop\shims\gallery-dl.exe",
        "$env:USERPROFILE\scoop\apps\gallery-dl\current\gallery-dl.exe",
        "$env:USERPROFILE\scoop\apps\python\current\Scripts\gallery-dl.exe",
        "$env:APPDATA\gallery-dl\gallery-dl.exe",
        "$env:ChocolateyInstall\bin\gallery-dl.exe"
    )
    "aria2c" = @(
        "$env:USERPROFILE\scoop\shims\aria2c.exe",
        "$env:USERPROFILE\scoop\apps\aria2\current\aria2c.exe",
        "$env:ChocolateyInstall\bin\aria2c.exe"
    )
    "ffmpeg" = @(
        "$env:USERPROFILE\scoop\shims\ffmpeg.exe",
        "$env:USERPROFILE\scoop\apps\ffmpeg\current\bin\ffmpeg.exe",
        "$env:ChocolateyInstall\bin\ffmpeg.exe"
    )
    "deno" = @(
        "$env:USERPROFILE\.deno\bin\deno.exe",
        "$env:USERPROFILE\scoop\shims\deno.exe",
        "$env:USERPROFILE\scoop\apps\deno\current\deno.exe",
        "$env:ChocolateyInstall\bin\deno.exe"
    )
    "n-m3u8dl-re" = @(
        "$env:USERPROFILE\scoop\shims\N_m3u8DL-RE.exe",
        "$env:USERPROFILE\scoop\shims\n-m3u8dl-re.exe",
        "$env:USERPROFILE\scoop\apps\n-m3u8dl-re\current\N_m3u8DL-RE.exe",
        "$env:ChocolateyInstall\bin\N_m3u8DL-RE.exe"
    )
}

# Python module equivalents for pip-installed tools
$Script:PythonModules = @{
    "yt-dlp"     = "yt_dlp"
    "gallery-dl" = "gallery_dl"
}

# ─────────────────────────────────────────────────────────────────────────────
# RESOLVE-DLTOOL :: Main Resolution Function
# ─────────────────────────────────────────────────────────────────────────────
function Resolve-DLTool {
    <#
    .SYNOPSIS
        Resolves the path to an external CLI tool with intelligent fallback.
    .DESCRIPTION
        Checks multiple locations in priority order:
        1. User config override (Get-DLConfig)
        2. Environment variable ($env:YTDLP_PATH, etc.)
        3. System PATH (Get-Command)
        4. Known install locations (Scoop, pip Scripts, Chocolatey)
        5. Python module mode (for pip-installed tools)
        
        Results are cached for performance.
    .PARAMETER Name
        The tool name to resolve (yt-dlp, gallery-dl, aria2c, ffmpeg).
    .PARAMETER NoCache
        Bypass cache and force re-resolution.
    .OUTPUTS
        Hashtable with: Found, Path, Mode, Version, Source
    .EXAMPLE
        $Tool = Resolve-DLTool -Name "yt-dlp"
        if ($Tool.Found) { & $Tool.Path --version }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")]
        [string]$Name,

        [switch]$NoCache
    )

    # Check cache first (unless bypassed)
    if (-not $NoCache -and $Script:ToolCache.ContainsKey($Name)) {
        Write-Verbose "[DLToolResolver] Cache hit for $Name"
        return $Script:ToolCache[$Name]
    }

    $Result = @{
        Found   = $false
        Path    = $null
        Mode    = "notfound"
        Version = $null
        Source  = $null
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Layer 1: User Config Override
    # ─────────────────────────────────────────────────────────────────────────
    $ConfigKey = "ToolPath_$($Name -replace '-', '')"  # "ToolPath_ytdlp"
    try {
        if (Get-Command Get-DLConfig -ErrorAction SilentlyContinue) {
            $AllConfig = Get-DLConfig
            $ConfigPath = if ($AllConfig -and $AllConfig.ContainsKey($ConfigKey)) { $AllConfig[$ConfigKey] } else { $null }
            if ($ConfigPath -and (Test-Path $ConfigPath)) {
                $Result.Found = $true
                $Result.Path = $ConfigPath
                $Result.Mode = "direct"
                $Result.Source = "config"
                Write-Verbose "[DLToolResolver] Found $Name via config: $ConfigPath"
                
                $Result.Version = Get-ToolVersion -Path $ConfigPath -Name $Name
                $Script:ToolCache[$Name] = $Result
                return $Result
            }
        }
    }
    catch {
        # ValidateSet rejection is expected if tool path keys not in config schema
        Write-Verbose "[DLToolResolver] Config lookup skipped: $($_.Exception.Message)"
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Layer 2: Environment Variable
    # ─────────────────────────────────────────────────────────────────────────
    $EnvVarName = ($Name -replace '-', '_').ToUpper() + "_PATH"  # "YT_DLP_PATH"
    $EnvPath = [Environment]::GetEnvironmentVariable($EnvVarName)
    if ($EnvPath -and (Test-Path $EnvPath)) {
        $Result.Found = $true
        $Result.Path = $EnvPath
        $Result.Mode = "direct"
        $Result.Source = "environment"
        Write-Verbose "[DLToolResolver] Found $Name via env var: $EnvPath"
        
        $Result.Version = Get-ToolVersion -Path $EnvPath -Name $Name
        $Script:ToolCache[$Name] = $Result
        return $Result
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Layer 3: System PATH (Get-Command)
    # ─────────────────────────────────────────────────────────────────────────
    $CandidateNames = if ($Name -eq "n-m3u8dl-re") { @("N_m3u8DL-RE", "n-m3u8dl-re") } else { @($Name) }
    foreach ($Cand in $CandidateNames) {
        $PathCommand = Get-Command $Cand -ErrorAction SilentlyContinue
        if ($PathCommand) {
            $Result.Found = $true
            $Result.Path = $PathCommand.Source
            $Result.Mode = "direct"
            $Result.Source = "path"
            Write-Verbose "[DLToolResolver] Found $Name in PATH: $($PathCommand.Source)"
            
            $Result.Version = Get-ToolVersion -Path $PathCommand.Source -Name $Name
            $Script:ToolCache[$Name] = $Result
            return $Result
        }
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Layer 4: Known Install Locations
    # ─────────────────────────────────────────────────────────────────────────
    if ($Script:KnownPaths.ContainsKey($Name)) {
        foreach ($KnownPath in $Script:KnownPaths[$Name]) {
            # Handle wildcard paths (for Python version directories)
            $ResolvedPaths = @()
            if ($KnownPath -match '\*') {
                $ResolvedPaths = @(Resolve-Path $KnownPath -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Path)
            }
            elseif (Test-Path $KnownPath) {
                $ResolvedPaths = @($KnownPath)
            }

            foreach ($ResolvedPath in $ResolvedPaths) {
                if (Test-Path $ResolvedPath) {
                    $Result.Found = $true
                    $Result.Path = $ResolvedPath
                    $Result.Mode = "direct"
                    
                    # Determine source from path
                    $Result.Source = switch -Regex ($ResolvedPath) {
                        'scoop\\shims' { "scoop_shim" }
                        'scoop\\apps\\python' { "pip_scripts" }
                        'scoop\\apps' { "scoop" }
                        'Chocolatey' { "chocolatey" }
                        'Python.*Scripts' { "pip_scripts" }
                        default { "known_path" }
                    }
                    
                    Write-Verbose "[DLToolResolver] Found $Name at known path: $ResolvedPath"
                    $Result.Version = Get-ToolVersion -Path $ResolvedPath -Name $Name
                    $Script:ToolCache[$Name] = $Result
                    return $Result
                }
            }
        }
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Layer 5: Python Module Mode (pip installed)
    # ─────────────────────────────────────────────────────────────────────────
    if ($Script:PythonModules.ContainsKey($Name)) {
        $ModuleName = $Script:PythonModules[$Name]
        
        try {
            # Check if Python can run the module
            $TestOutput = python -m $ModuleName --version 2>&1
            if ($LASTEXITCODE -eq 0) {
                $Result.Found = $true
                $Result.Path = "python -m $ModuleName"
                $Result.Mode = "module"
                $Result.Source = "python_module"
                
                # Extract version from output
                if ($TestOutput -match '(\d{4}\.\d{2}\.\d{2}|\d+\.\d+\.\d+)') {
                    $Result.Version = $Matches[1]
                }
                
                Write-Verbose "[DLToolResolver] Found $Name as Python module: $ModuleName"
                $Script:ToolCache[$Name] = $Result
                return $Result
            }
        }
        catch {
            Write-Verbose "[DLToolResolver] Python module check failed for $ModuleName"
        }
    }

    # ─────────────────────────────────────────────────────────────────────────
    # Not Found
    # ─────────────────────────────────────────────────────────────────────────
    Write-Verbose "[DLToolResolver] $Name not found in any location"
    $Script:ToolCache[$Name] = $Result
    return $Result
}

# ─────────────────────────────────────────────────────────────────────────────
# GET-TOOLVERSION :: Extract version from tool
# ─────────────────────────────────────────────────────────────────────────────
function Get-ToolVersion {
    param(
        [string]$Path,
        [string]$Name
    )

    try {
        $VersionOutput = & $Path --version 2>&1 | Select-Object -First 1
        if ($VersionOutput -match '(\d{4}\.\d{2}\.\d{2}|\d+\.\d+\.\d+)') {
            return $Matches[1]
        }
    }
    catch {
        # Silent failure - version is optional
    }

    return $null
}

# ─────────────────────────────────────────────────────────────────────────────
# INVOKE-DLTOOL :: Execute tool with correct invocation method
# ─────────────────────────────────────────────────────────────────────────────
function Invoke-DLTool {
    <#
    .SYNOPSIS
        Executes a resolved tool with the correct invocation method.
    .DESCRIPTION
        Handles both direct path invocation and Python module mode automatically.
    .PARAMETER Name
        The tool name to invoke.
    .PARAMETER Arguments
        Arguments to pass to the tool.
    .EXAMPLE
        Invoke-DLTool -Name "yt-dlp" -Arguments @("--version")
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")]
        [string]$Name,

        [string[]]$Arguments
    )

    $Tool = Resolve-DLTool -Name $Name
    
    if (-not $Tool.Found) {
        throw "$Name is not installed. Use 'winget install' or 'pip install $Name' to install."
    }

    if ($Tool.Mode -eq "module") {
        $ModuleName = $Script:PythonModules[$Name]
        return python -m $ModuleName @Arguments
    }
    else {
        return & $Tool.Path @Arguments
    }
}

# ─────────────────────────────────────────────────────────────────────────────
# CLEAR-DLTOOLCACHE :: Reset the tool cache
# ─────────────────────────────────────────────────────────────────────────────
function Clear-DLToolCache {
    <#
    .SYNOPSIS
        Clears the tool resolution cache.
    .DESCRIPTION
        Forces re-resolution of tools on next Resolve-DLTool call.
        Useful after installing/updating tools.
    #>
    $Script:ToolCache = @{}
    Write-Verbose "[DLToolResolver] Cache cleared"
}

# ─────────────────────────────────────────────────────────────────────────────
# TEST-DLTOOLINSTALLED :: Quick boolean check
# ─────────────────────────────────────────────────────────────────────────────
function Test-DLToolInstalled {
    <#
    .SYNOPSIS
        Quick check if a tool is available.
    .PARAMETER Name
        The tool name to check.
    .OUTPUTS
        Boolean indicating if tool is available.
    #>
    param(
        [Parameter(Mandatory)]
        [ValidateSet("yt-dlp", "gallery-dl", "aria2c", "ffmpeg", "deno", "n-m3u8dl-re")]
        [string]$Name
    )

    $Tool = Resolve-DLTool -Name $Name
    return $Tool.Found
}
