# ==============================================================================
#  Invoke-EXWorkspaceDoctor (ex-doctor) :: Unified Workspace Health Diagnostics
# ==============================================================================

function New-EXDoctorCheckItem {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Category,

        [Parameter(Mandatory = $true)]
        [string]$Check,

        [Parameter(Mandatory = $true)]
        [ValidateSet('PASS', 'WARN', 'FAIL')]
        [string]$Status,

        [Parameter()]
        [string]$Detail = '',

        [Parameter()]
        [string]$FixHint = ''
    )

    return [PSCustomObject]@{
        Category = $Category
        Check    = $Check
        Status   = $Status
        Detail   = $Detail
        FixHint  = $FixHint
    }
}

function Test-EXDoctorJsonFile {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Category,

        [Parameter(Mandatory = $true)]
        [string]$Check,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [switch]$Required,

        [Parameter()]
        [string]$FixHint = 'Inspect or regenerate the JSON configuration file.'
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $status = if ($Required) { 'FAIL' } else { 'WARN' }
        return New-EXDoctorCheckItem -Category $Category -Check $Check -Status $status -Detail "Missing: $Path" -FixHint $FixHint
    }

    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return New-EXDoctorCheckItem -Category $Category -Check $Check -Status 'FAIL' -Detail "Empty JSON file: $Path" -FixHint $FixHint
        }

        $null = $raw | ConvertFrom-Json -ErrorAction Stop
        return New-EXDoctorCheckItem -Category $Category -Check $Check -Status 'PASS' -Detail "Valid JSON ($Path)" -FixHint ''
    }
    catch {
        return New-EXDoctorCheckItem -Category $Category -Check $Check -Status 'FAIL' -Detail "Invalid JSON: $($_.Exception.Message)" -FixHint $FixHint
    }
}

function Test-EXDoctorPythonVenv {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$RequirementsPath,

        [Parameter(Mandatory = $true)]
        [string]$MarkerPath
    )

    if (-not (Test-Path -LiteralPath $RequirementsPath -PathType Leaf)) {
        return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'WARN' -Detail "requirements.txt not found: $RequirementsPath" -FixHint 'Verify EmptyX.Downloader Python resources.'
    }

    try {
        $expectedHash = (Get-FileHash -LiteralPath $RequirementsPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
    }
    catch {
        return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'FAIL' -Detail "Failed to hash requirements.txt: $($_.Exception.Message)" -FixHint 'Check read permissions on requirements.txt.'
    }

    if (-not (Test-Path -LiteralPath $MarkerPath -PathType Leaf)) {
        return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'WARN' -Detail '.venv/.requirements.sha256 missing (not synced yet)' -FixHint 'Run Update-DLTools to sync .venv dependencies.'
    }

    try {
        $recordedHash = (Get-Content -LiteralPath $MarkerPath -Raw -Encoding UTF8 -ErrorAction Stop).Trim().ToLowerInvariant()
        if ($recordedHash -eq $expectedHash) {
            return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'PASS' -Detail "SHA-256 matches ($($expectedHash.Substring(0, 12))...)" -FixHint ''
        }

        return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'WARN' -Detail 'Dependency drift detected: requirements.txt changed since last .venv sync' -FixHint 'Run Update-DLTools to resync .venv packages.'
    }
    catch {
        return New-EXDoctorCheckItem -Category 'Python' -Check 'Downloader .venv Drift' -Status 'FAIL' -Detail "Failed to read .requirements.sha256: $($_.Exception.Message)" -FixHint 'Run Update-DLTools to rebuild the hash marker.'
    }
}

function Invoke-EXWorkspaceDoctor {
    <#
    .SYNOPSIS
    Runs unified health diagnostics across EmptyX workspace modules, configs, Python .venv, and CLI tools.
    .DESCRIPTION
    Checks Core runtime health, JSON config validity, Theme/EXVS health, Downloader Python .venv
    SHA-256 drift, Downloader offline auth, CLI tooling availability, and optional profile module
    import timings. Renders output via EmptyX.Theme with Format-Table fallback, or structured JSON.
    .PARAMETER IncludeProfileTiming
    Measures cold import timing for core EmptyX modules in isolated pwsh -NoProfile probes.
    .PARAMETER Json
    Outputs the structured diagnostic report as JSON.
    .PARAMETER SkipNetwork
    Ensures strictly offline checks only (skips any online auth probes).
    .EXAMPLE
    Invoke-EXWorkspaceDoctor
    .EXAMPLE
    ex-doctor -Json -SkipNetwork
    .EXAMPLE
    ex-doctor -IncludeProfileTiming
    #>
    [CmdletBinding()]
    [Alias('ex-doctor')]
    param(
        [Parameter()]
        [switch]$IncludeProfileTiming,

        [Parameter()]
        [switch]$Json,

        [Parameter()]
        [switch]$SkipNetwork
    )

    $ModulesDir = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $DataRoot = if (Get-Command -Name 'Get-EXDataRoot' -ErrorAction SilentlyContinue) {
        Get-EXDataRoot
    }
    else {
        Join-Path $HOME '.config\emptyx'
    }

    $Checks = [System.Collections.Generic.List[object]]::new()

    # 1. Core Health
    if (Get-Command -Name 'Test-EXCore' -ErrorAction SilentlyContinue) {
        try {
            $coreResult = Test-EXCore 6>$null
            if ($coreResult -and $coreResult.Healthy) {
                $Checks.Add((New-EXDoctorCheckItem -Category 'Core' -Check 'Test-EXCore' -Status 'PASS' -Detail "$($coreResult.ChecksPassed)/$($coreResult.ChecksTotal) checks passed"))
            }
            else {
                $detail = if ($coreResult) { "$($coreResult.ChecksPassed)/$($coreResult.ChecksTotal) checks passed" } else { 'Test-EXCore returned empty result' }
                $Checks.Add((New-EXDoctorCheckItem -Category 'Core' -Check 'Test-EXCore' -Status 'FAIL' -Detail $detail -FixHint 'Run Test-EXCore -Detailed to inspect failing checks.'))
            }
        }
        catch {
            $Checks.Add((New-EXDoctorCheckItem -Category 'Core' -Check 'Test-EXCore' -Status 'FAIL' -Detail $_.Exception.Message -FixHint 'Run Test-EXCore -Detailed to diagnose core errors.'))
        }
    }
    else {
        $Checks.Add((New-EXDoctorCheckItem -Category 'Core' -Check 'Test-EXCore' -Status 'WARN' -Detail 'Test-EXCore command not available' -FixHint 'Import-Module EmptyX.Core'))
    }

    $Checks.Add((Test-EXDoctorJsonFile -Category 'Core' -Check 'Core Config JSON' -Path (Join-Path $HOME '.emptyx\config.json') -FixHint 'Inspect or reset ~/.emptyx/config.json.'))
    $Checks.Add((Test-EXDoctorJsonFile -Category 'Core' -Check 'Modules Config JSON' -Path (Join-Path $DataRoot 'modules-config.json') -FixHint 'Inspect or repair modules-config.json via EmptyX.Config.'))

    # 2. Theme & Prompt
    if (Get-Command -Name 'Test-EXVSHealth' -ErrorAction SilentlyContinue) {
        try {
            $themeResult = Test-EXVSHealth 6>$null
            $themeStatus = if ($themeResult.Status -eq 'Healthy') {
                'PASS'
            }
            elseif ($themeResult.Status -like 'Degraded*') {
                'WARN'
            }
            else {
                'FAIL'
            }
            $themeFix = if ($themeStatus -eq 'PASS') { '' } else { 'Run Test-EXVSHealth -Fix to repair Python/Rich bridge.' }
            $Checks.Add((New-EXDoctorCheckItem -Category 'Theme' -Check 'Test-EXVSHealth' -Status $themeStatus -Detail $themeResult.Status -FixHint $themeFix))
        }
        catch {
            $Checks.Add((New-EXDoctorCheckItem -Category 'Theme' -Check 'Test-EXVSHealth' -Status 'FAIL' -Detail $_.Exception.Message -FixHint 'Run Test-EXVSHealth -Fix to diagnose EXVS.'))
        }
    }
    else {
        $Checks.Add((New-EXDoctorCheckItem -Category 'Theme' -Check 'Test-EXVSHealth' -Status 'WARN' -Detail 'EmptyX.Theme not loaded' -FixHint 'Import-Module EmptyX.Theme'))
    }

    $Checks.Add((Test-EXDoctorJsonFile -Category 'Theme' -Check 'Theme Palette JSON' -Path (Join-Path $ModulesDir 'EmptyX.Theme\Private\themes.json') -Required -FixHint 'Restore Modules/EmptyX.Theme/Private/themes.json.'))
    $Checks.Add((Test-EXDoctorJsonFile -Category 'Theme' -Check 'Posh Theme JSON' -Path (Join-Path $HOME '.config\emptyx\posh-theme.json') -FixHint 'Run Set-PoshTheme to regenerate posh-theme.json.'))

    # 3. Python .venv Integrity
    $ReqPath = Join-Path $ModulesDir 'EmptyX.Downloader\Private\Resources\Python\requirements.txt'
    $MarkerPath = Join-Path $ModulesDir 'EmptyX.Downloader\Private\Resources\Python\.venv\.requirements.sha256'
    $Checks.Add((Test-EXDoctorPythonVenv -RequirementsPath $ReqPath -MarkerPath $MarkerPath))

    # 4. Downloader Auth (offline check only)
    if (Get-Command -Name 'Test-IGAuth' -ErrorAction SilentlyContinue) {
        try {
            $authResult = Test-IGAuth 6>$null
            if ($authResult -and $authResult.IsValid) {
                $Checks.Add((New-EXDoctorCheckItem -Category 'Downloader' -Check 'Instagram Auth' -Status 'PASS' -Detail "Mode: $($authResult.AuthMode) ($($authResult.AuthSource))"))
            }
            elseif ($authResult -and $authResult.Errors -and $authResult.Errors.Count -gt 0) {
                $Checks.Add((New-EXDoctorCheckItem -Category 'Downloader' -Check 'Instagram Auth' -Status 'FAIL' -Detail ($authResult.Errors -join '; ') -FixHint 'Run Set-IGAuth or Test-IGAuth to fix credentials.'))
            }
            else {
                $warnDetail = if ($authResult -and $authResult.Warnings -and $authResult.Warnings.Count -gt 0) {
                    $authResult.Warnings -join '; '
                }
                else {
                    'Instagram auth not configured'
                }
                $Checks.Add((New-EXDoctorCheckItem -Category 'Downloader' -Check 'Instagram Auth' -Status 'WARN' -Detail $warnDetail -FixHint 'Run Set-IGAuth to configure Instagram credentials.'))
            }
        }
        catch {
            $Checks.Add((New-EXDoctorCheckItem -Category 'Downloader' -Check 'Instagram Auth' -Status 'FAIL' -Detail $_.Exception.Message -FixHint 'Run Test-IGAuth to inspect downloader auth.'))
        }
    }
    else {
        $Checks.Add((New-EXDoctorCheckItem -Category 'Downloader' -Check 'Instagram Auth' -Status 'WARN' -Detail 'EmptyX.Downloader not loaded (offline check skipped)' -FixHint 'Import-Module EmptyX.Downloader; Test-IGAuth'))
    }

    # 5. CLI Tooling
    $CliTools = @('pwsh', 'python', 'fzf', 'ffmpeg', 'oh-my-posh', 'git')
    foreach ($Tool in $CliTools) {
        $Found = Get-Command -Name $Tool -ErrorAction SilentlyContinue
        if ($Found) {
            $Checks.Add((New-EXDoctorCheckItem -Category 'CLI' -Check $Tool -Status 'PASS' -Detail $Found.Source))
        }
        else {
            $Checks.Add((New-EXDoctorCheckItem -Category 'CLI' -Check $Tool -Status 'WARN' -Detail "$Tool not found in PATH" -FixHint "Install $Tool and ensure it is on PATH."))
        }
    }

    # 6. Optional Profile Startup Timing
    if ($IncludeProfileTiming) {
        $TargetModules = @('EmptyX.Core', 'EmptyX.Theme', 'EmptyX.Config', 'EmptyX.Downloader')
        foreach ($ModName in $TargetModules) {
            $ManifestPath = Join-Path $ModulesDir "$ModName\$ModName.psd1"
            if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
                $Checks.Add((New-EXDoctorCheckItem -Category 'Profile' -Check "Import $ModName" -Status 'WARN' -Detail "Manifest not found: $ManifestPath" -FixHint "Verify $ModName installation."))
                continue
            }

            try {
                $escapedManifest = $ManifestPath -replace "'", "''"
                $probeCmd = "(Measure-Command { Import-Module '$escapedManifest' -Force -ErrorAction Stop }).TotalMilliseconds"
                $rawMs = & pwsh -NoProfile -NonInteractive -Command $probeCmd 2>$null | Select-Object -Last 1
                $elapsedMs = 0.0
                if ([double]::TryParse(($rawMs -as [string]), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$elapsedMs)) {
                    $rounded = [Math]::Round($elapsedMs, 1)
                    $timingStatus = if ($rounded -lt 500) { 'PASS' } elseif ($rounded -lt 1500) { 'WARN' } else { 'FAIL' }
                    $timingFix = if ($timingStatus -eq 'PASS') { '' } else { "Review $ModName startup work or lazy-loading." }
                    $Checks.Add((New-EXDoctorCheckItem -Category 'Profile' -Check "Import $ModName" -Status $timingStatus -Detail "$rounded ms" -FixHint $timingFix))
                }
                else {
                    $Checks.Add((New-EXDoctorCheckItem -Category 'Profile' -Check "Import $ModName" -Status 'WARN' -Detail 'Unable to parse timing output' -FixHint "Run Measure-Command { Import-Module $ModName -Force } manually."))
                }
            }
            catch {
                $Checks.Add((New-EXDoctorCheckItem -Category 'Profile' -Check "Import $ModName" -Status 'FAIL' -Detail $_.Exception.Message -FixHint "Test Import-Module $ModName -Force manually."))
            }
        }
    }

    $PassCount = @($Checks | Where-Object { $_.Status -eq 'PASS' }).Count
    $WarnCount = @($Checks | Where-Object { $_.Status -eq 'WARN' }).Count
    $FailCount = @($Checks | Where-Object { $_.Status -eq 'FAIL' }).Count
    $OverallStatus = if ($FailCount -gt 0) { 'FAIL' } elseif ($WarnCount -gt 0) { 'WARN' } else { 'PASS' }

    $Report = [PSCustomObject]@{
        Timestamp     = (Get-Date).ToString('o')
        OverallStatus = $OverallStatus
        SkipNetwork   = [bool]$SkipNetwork
        Summary       = [PSCustomObject]@{
            Pass  = $PassCount
            Warn  = $WarnCount
            Fail  = $FailCount
            Total = $Checks.Count
        }
        Checks        = @($Checks)
    }

    if ($Json) {
        return ($Report | ConvertTo-Json -Depth 6)
    }

    $HasSerene = (Get-Command -Name 'Write-SereneRule' -ErrorAction SilentlyContinue) -and
        (Get-Command -Name 'Write-SereneTable' -ErrorAction SilentlyContinue) -and
        (Get-Command -Name 'Write-SereneBadge' -ErrorAction SilentlyContinue)

    if ($HasSerene) {
        Write-SereneRule -Label 'EmptyX Workspace Doctor' -Style 'accent'
        $Checks | Select-Object Category, Check, Status, Detail, FixHint | Write-SereneTable -Title 'Workspace Diagnostics'
        $OverallBadgeStyle = switch ($OverallStatus) {
            'PASS' { 'Success' }
            'WARN' { 'Warning' }
            default { 'Error' }
        }
        Write-SereneBadge -Text "OVERALL $OverallStatus" -Style $OverallBadgeStyle -NoNewline
        Write-SereneBadge -Text "PASS $PassCount" -Style 'Success' -NoNewline
        Write-SereneBadge -Text "WARN $WarnCount" -Style 'Warning' -NoNewline
        Write-SereneBadge -Text "FAIL $FailCount" -Style 'Error'
        return
    }

    $Checks | Select-Object Category, Check, Status, Detail, FixHint | Format-Table -AutoSize
}

Set-Alias -Name 'ex-doctor' -Value Invoke-EXWorkspaceDoctor -Scope Global
