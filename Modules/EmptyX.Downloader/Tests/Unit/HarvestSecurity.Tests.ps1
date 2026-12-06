# Tests/Unit/HarvestSecurity.Tests.ps1
# ==============================================================================
#  Blueprint 06 Phase 2: Isolated IPC Temp Paths & Harvest Launch Guard Tests
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:PythonEnvPath = Join-Path $script:ModuleRoot "Private\Core\PythonEnv.ps1"
    $script:JavHarvestPath = Join-Path $script:ModuleRoot "Private\Engines\JAV\JAVHarvest.ps1"
    $script:LgHarvestPath = Join-Path $script:ModuleRoot "Private\Engines\LeakGallery\LeakGalleryHarvest.ps1"

    . $script:PythonEnvPath
    . (Join-Path $script:ModuleRoot "Private\Core\History.ps1")
    . $script:JavHarvestPath
    $Script:DLModuleRoot = $script:ModuleRoot
}

Describe "Blueprint 06 Phase 2: Isolated IPC Temp Paths (BP6-G03)" {
    It "New-DLTempJsonPath returns unique .json paths inside EmptyX\Downloader\ipc (not root %TEMP%)" {
        $Path1 = New-DLTempJsonPath
        $Path2 = New-DLTempJsonPath
        $PrefixedPath = New-DLTempJsonPath -Prefix "ig"

        $Path1 | Should -Not -BeNullOrEmpty
        $Path2 | Should -Not -BeNullOrEmpty
        $PrefixedPath | Should -Not -BeNullOrEmpty
        $Path1 | Should -Not -Be $Path2
        $Path1 | Should -Match '\.json$'
        (Split-Path -Path $PrefixedPath -Leaf) | Should -Match '^ig_[0-9a-f]{32}\.json$'

        $ParentDir = Split-Path -Path $Path1 -Parent
        Test-Path -Path $ParentDir -PathType Container | Should -BeTrue
        $ParentDir | Should -Match 'EmptyX[\\/]Downloader[\\/]ipc$'

        $RootTemp = [System.IO.Path]::GetTempPath().TrimEnd('\', '/')
        $ParentDir.TrimEnd('\', '/') | Should -Not -Be $RootTemp
    }

    It "JAVHarvest.ps1 and LeakGalleryHarvest.ps1 use New-DLTempJsonPath instead of GetTempFileName" {
        $JavSource = Get-Content -Path $script:JavHarvestPath -Raw -Encoding UTF8
        $LgSource = Get-Content -Path $script:LgHarvestPath -Raw -Encoding UTF8

        $JavSource | Should -Not -Match 'GetTempFileName'
        $JavSource | Should -Match 'New-DLTempJsonPath'
        $LgSource | Should -Not -Match 'GetTempFileName'
        $LgSource | Should -Match 'New-DLTempJsonPath'
    }
}

Describe "Blueprint 06 Phase 2: JAVHarvest Output Containment & Media Extension Guard (BP6-G04)" {
    BeforeEach {
        $script:OutDir = Join-Path $TestDrive ("missav_out_" + [guid]::NewGuid().ToString('N'))
        $script:OutsideDir = Join-Path $TestDrive ("outside_" + [guid]::NewGuid().ToString('N'))
        New-Item -Path $script:OutDir -ItemType Directory -Force | Out-Null
        New-Item -Path $script:OutsideDir -ItemType Directory -Force | Out-Null

        # Fake Python script that parses --json-file and writes a controlled JSON payload
        $script:FakePy = Join-Path $TestDrive ("fake_py_" + [guid]::NewGuid().ToString('N') + ".ps1")
        $script:PayloadPath = Join-Path $TestDrive ("payload_" + [guid]::NewGuid().ToString('N') + ".json")
        @"
param([Parameter(ValueFromRemainingArguments = `$true)][string[]]`$Rest)
`$idx = [Array]::IndexOf(`$Rest, '--json-file')
if (`$idx -ge 0 -and (`$idx + 1) -lt `$Rest.Count) {
    Copy-Item -Path '$($script:PayloadPath)' -Destination `$Rest[`$idx + 1] -Force
}
"@ | Set-Content -Path $script:FakePy -Encoding UTF8

        $Script:DLPythonPath = $script:FakePy
        Mock Initialize-DLPython { return $true }
        Mock Test-DLHistoryExists { return $false }
        Mock Add-DLHistoryRecord { return $null }
        Mock Start-Process {}
        Mock Invoke-Item {}
        Mock Write-Host {}
    }

    It "Skips Start-Process and Invoke-Item with warning when file_path is outside Output directory" {
        $OutsideMp4 = Join-Path $script:OutsideDir "escape.mp4"
        "fake-video" | Set-Content -Path $OutsideMp4 -Encoding UTF8

        @{
            success    = $true
            code       = "SSIS-999"
            title      = "Escape Test"
            actresses  = @("Test")
            file_path  = $OutsideMp4
            size_bytes = 1048576
            speed_str  = "10 MB/s"
            page_url   = "https://missav.com/ssis-999"
        } | ConvertTo-Json -Depth 4 | Set-Content -Path $script:PayloadPath -Encoding UTF8

        $Warnings = $null
        $Res = Invoke-MissAVDownload -Target "SSIS-999" -Output $script:OutDir -ToolPath "ffmpeg" -Open -Play -WarningVariable Warnings 3>$null

        $Res.Status | Should -Be "Success"
        Should -Invoke Start-Process -Times 0
        Should -Invoke Invoke-Item -Times 0
        ($Warnings -join " ") | Should -Match 'outside|blocked|unsafe'
    }

    It "Skips Start-Process and Invoke-Item with warning when file_path has non-media extension (.exe / .ps1)" {
        $BadExe = Join-Path $script:OutDir "payload.exe"
        "MZ" | Set-Content -Path $BadExe -Encoding UTF8

        @{
            success    = $true
            code       = "SSIS-998"
            title      = "Exe Test"
            actresses  = @("Test")
            file_path  = $BadExe
            size_bytes = 1048576
            speed_str  = "10 MB/s"
            page_url   = "https://missav.com/ssis-998"
        } | ConvertTo-Json -Depth 4 | Set-Content -Path $script:PayloadPath -Encoding UTF8

        $Warnings = $null
        $Res = Invoke-MissAVDownload -Target "SSIS-998" -Output $script:OutDir -ToolPath "ffmpeg" -Open -Play -WarningVariable Warnings 3>$null

        $Res.Status | Should -Be "Success"
        Should -Invoke Start-Process -Times 0
        Should -Invoke Invoke-Item -Times 0
        ($Warnings -join " ") | Should -Match 'extension|blocked|unsafe'
    }

    It "Allows Invoke-Item when file_path is inside Output directory with allowed media extension (.mp4)" {
        $GoodMp4 = Join-Path $script:OutDir "SSIS-123.mp4"
        "valid-mp4" | Set-Content -Path $GoodMp4 -Encoding UTF8

        @{
            success    = $true
            code       = "SSIS-123"
            title      = "Safe Video"
            actresses  = @("Test")
            file_path  = $GoodMp4
            size_bytes = 2097152
            speed_str  = "12 MB/s"
            page_url   = "https://missav.com/ssis-123"
        } | ConvertTo-Json -Depth 4 | Set-Content -Path $script:PayloadPath -Encoding UTF8

        $Res = Invoke-MissAVDownload -Target "SSIS-123" -Output $script:OutDir -ToolPath "ffmpeg" -Play

        $Res.Status | Should -Be "Success"
        Should -Invoke Invoke-Item -Times 1
    }
}
