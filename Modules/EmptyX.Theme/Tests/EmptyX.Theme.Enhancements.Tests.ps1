BeforeAll {
    $ModulePath = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $ModulePath "EmptyX.Theme.psd1") -Force
}

Describe "EmptyX.Theme Enhancements" {

    Context "Health Check" {
        It "Should export Test-EXVSHealth" {
            (Get-Command Test-EXVSHealth -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        }

        It "Should return a health report object" {
            $Report = Test-EXVSHealth
            $Report | Should -BeOfType [System.Management.Automation.PSCustomObject]
            $Report.Status | Should -Not -BeNullOrEmpty
        }
    }

    Context "Performance Optimization (Caching)" {
        It "Should cache the palette reference" {
            InModuleScope "EmptyX.Theme" {
                Mock Set-EXConfig {}
                Mock Write-SereneLog {}
                Set-SerenePalette -Name "Serene"

                $First = Get-SerenePalette
                $Second = Get-SerenePalette

                [object]::ReferenceEquals($First, $Second) | Should -BeTrue
            }
        }

        It "Should invalidate cache when theme changes" {
            InModuleScope "EmptyX.Theme" {
                Mock Set-EXConfig {}
                Mock Write-SereneLog {}
                Set-SerenePalette -Name "Serene"
                $Serene = Get-SerenePalette

                Set-SerenePalette -Name "Dracula"
                $Dracula = Get-SerenePalette

                [object]::ReferenceEquals($Serene, $Dracula) | Should -BeFalse
                $Dracula | Should -BeOfType [hashtable]
                $Dracula.primary | Should -Not -Be $Serene.primary
            }
        }
    }

    Context "Blueprint 09: Runtime Hardening & Hidden Handlers" {
        It "Should export Write-SereneTree, Write-SereneSyntax, Write-SereneJson, and Write-SereneColumns" {
            foreach ($Cmd in @("Write-SereneTree", "Write-SereneSyntax", "Write-SereneJson", "Write-SereneColumns")) {
                (Get-Command $Cmd -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
            }
        }

        It "Should convert hex colors to ANSI TrueColor and respect NO_COLOR" {
            InModuleScope "EmptyX.Theme" {
                $Prev = $env:NO_COLOR
                try {
                    $env:NO_COLOR = $null
                    $Ansi = ConvertFrom-HexToAnsiFg -Hex "#88c0d0"
                    $Ansi | Should -Match "\x1b\[38;2;136;192;208m"

                    $env:NO_COLOR = "1"
                    (ConvertFrom-HexToAnsiFg -Hex "#88c0d0") | Should -Be ""
                }
                finally {
                    $env:NO_COLOR = $Prev
                }
            }
        }

        It "Should accept pipeline objects in Write-SereneTable" {
            InModuleScope "EmptyX.Theme" {
                Mock Invoke-EXVS { $script:CapturedPayload = $Payload; $script:CapturedMode = $Mode }

                @(
                    [PSCustomObject]@{ Name = "Core"; Status = "OK" },
                    [PSCustomObject]@{ Name = "Theme"; Status = "OK" }
                ) | Write-SereneTable -Title "Modules"

                Should -Invoke Invoke-EXVS -Times 1 -Exactly
                $script:CapturedMode | Should -Be "table"
                $script:CapturedPayload.title | Should -Be "Modules"
                $script:CapturedPayload.rows.Count | Should -Be 2
            }
        }

        It "Should dispatch Write-SereneTree, Write-SereneSyntax, Write-SereneJson, and Write-SereneColumns to Invoke-EXVS" {
            InModuleScope "EmptyX.Theme" {
                Mock Invoke-EXVS {}

                Write-SereneTree -Label "Root" -Data @{ src = @("a.ps1") }
                Write-SereneSyntax -Code "Write-Output 1" -Language powershell -NoLineNumbers
                @{ ok = $true } | Write-SereneJson -Title "Meta"
                Write-SereneColumns -Items @("A", "B") -Title "Cols" -Cards

                Should -Invoke Invoke-EXVS -Times 1 -ParameterFilter { $Mode -eq "tree" }
                Should -Invoke Invoke-EXVS -Times 1 -ParameterFilter { $Mode -eq "syntax" -and $Payload.line_numbers -eq $false }
                Should -Invoke Invoke-EXVS -Times 1 -ParameterFilter { $Mode -eq "syntax_json" -and $Payload.title -eq "Meta" }
                Should -Invoke Invoke-EXVS -Times 1 -ParameterFilter { $Mode -eq "columns" -and $Payload.title -eq "Cols" -and $Payload.cards -eq $true }
            }
        }
    }

    Context "Blueprint 10: 3-Layer Tokens & Production Primitives" {
        It "Should export all 6 new Blueprint 10 cmdlets" {
            foreach ($Cmd in @(
                "Invoke-SereneTask",
                "Read-SereneMultiSelect",
                "Read-SereneFuzzySelect",
                "Write-SereneTimeline",
                "Write-SereneBadge",
                "Write-SereneMarkdown"
            )) {
                (Get-Command $Cmd -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
            }
        }

        It "Should list all 8 themes from themes.json and return 3-layer detailed tokens" {
            $Themes = Get-EXVSThemes
            $Themes.Count | Should -BeGreaterOrEqual 8
            ($Themes.Name) | Should -Contain "Monokai"
            ($Themes.Name) | Should -Contain "Catppuccin"

            InModuleScope "EmptyX.Theme" {
                Mock Set-EXConfig {}
                Mock Write-SereneLog {}
                Set-SerenePalette -Name "Catppuccin"
                $env:EXVS_THEME | Should -Be "Catppuccin"

                $Detailed = Get-SerenePalette -Detailed
                $Detailed.semantic["bg.base"] | Should -Be "#1e1e2e"
                $Detailed.component["badge.bg"] | Should -Be "#313244"
                $Detailed.flat.primary | Should -Be "#cba6f7"
            }
        }

        It "Should run scriptblock in Invoke-SereneTask with PassThru and propagate errors" {
            $Prev = $env:NO_COLOR
            try {
                $env:NO_COLOR = "1"
                $Val = Invoke-SereneTask -Message "Compute" -Action { 21 * 2 } -PassThru
                $Val | Should -Be 42

                { Invoke-SereneTask -Message "FailTest" -Action { throw "BoomBP10" } } | Should -Throw "*BoomBP10*"
            }
            finally {
                $env:NO_COLOR = $Prev
            }
        }

        It "Should render Write-SereneTimeline and Write-SereneBadge without throwing and skip conditional wizard steps" {
            $Prev = $env:NO_COLOR
            try {
                $env:NO_COLOR = "1"
                {
                    Write-SereneTimeline -Title "Deploy" -Steps @(
                        @{ label = "Init"; status = "done"; duration = "0.1s" },
                        @{ label = "Run"; status = "active"; detail = "phase 2" }
                    )
                    Write-SereneBadge -Text "OK" -Style Success -NoNewline
                    Write-SereneBadge -Text "BP10" -Style Info
                } | Should -Not -Throw
            }
            finally {
                $env:NO_COLOR = $Prev
            }

            InModuleScope "EmptyX.Theme" {
                Mock Write-SereneRule {}
                Mock Read-SereneConfirm { return $false }
                Mock Read-SereneInput { return "should-not-run" }

                $Res = Write-SereneWizard -Title "CondTest" -Steps @(
                    @{ name = "enable"; message = "Enable?"; type = "confirm" },
                    @{ name = "secret"; message = "Secret?"; type = "input"; when = { param($s) $s.enable -eq $true } }
                )
                $Res.enable | Should -Be $false
                $Res.ContainsKey("secret") | Should -Be $false
                Should -Invoke Read-SereneInput -Times 0
            }
        }
    }

    Context "Blueprint 11: Shared exvs_tui Kit, NDJSON Worker & Shell Sync" {
        It "Should export Start-EXVSWorker and Stop-EXVSWorker" {
            (Get-Command Start-EXVSWorker -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
            (Get-Command Stop-EXVSWorker -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        }

        It "Should run Start-EXVSWorker -> Invoke-EXVS -> Stop-EXVSWorker cleanly with zero orphans" {
            $Prev = $env:NO_COLOR
            try {
                $env:NO_COLOR = "1"
                $Proc = Start-EXVSWorker
                $Proc | Should -Not -BeNullOrEmpty
                $Proc.HasExited | Should -BeFalse
                $WorkerPid = $Proc.Id

                $Out1 = Invoke-EXVS -Mode text -Payload @{ text = "WORKER_PING_1" }
                $Out2 = Invoke-EXVS -Mode text -Payload @{ text = "WORKER_PING_2" }
                ($Out1 -join "`n") | Should -Match "WORKER_PING_1"
                ($Out2 -join "`n") | Should -Match "WORKER_PING_2"

                Stop-EXVSWorker
                (Get-Process -Id $WorkerPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
            }
            finally {
                Stop-EXVSWorker -ErrorAction SilentlyContinue
                $env:NO_COLOR = $Prev
            }
        }

        It "Should export EXVS_THEME and EXVS_GLYPH_THEME on Set-SerenePalette" {
            InModuleScope "EmptyX.Theme" {
                Mock Set-EXConfig {}
                Mock Write-SereneLog {}
                Set-SerenePalette -Name "TokyoNight"
                $env:EXVS_THEME | Should -Be "TokyoNight"
                $env:EXVS_GLYPH_THEME | Should -Not -BeNullOrEmpty
            }
        }

        It "Should preserve UTF-8 text through persistent EXVS worker" {
            $Prev = $env:NO_COLOR
            try {
                $env:NO_COLOR = "1"
                $Proc = Start-EXVSWorker
                $Proc | Should -Not -BeNullOrEmpty
                $WorkerPid = $Proc.Id

                $Text = "UTF8_WORKER_Caf$([char]0x00E9)"
                $Out = Invoke-EXVS -Mode text -Payload @{ text = $Text }
                ($Out -join "`n") | Should -Match ([regex]::Escape($Text))

                Stop-EXVSWorker
                (Get-Process -Id $WorkerPid -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
            }
            finally {
                Stop-EXVSWorker -ErrorAction SilentlyContinue
                $env:NO_COLOR = $Prev
            }
        }

        It "Should recover transparently when worker exits mid-request without sentinel" {
            $Prev = $env:NO_COLOR
            try {
                $env:NO_COLOR = "1"
                InModuleScope "EmptyX.Theme" {
                    $Psi = [System.Diagnostics.ProcessStartInfo]::new()
                    $Psi.FileName = (Get-Command python -ErrorAction Stop).Source
                    $Psi.Arguments = '-c "import sys; sys.stdin.readline(); sys.exit(1)"'
                    $Psi.UseShellExecute = $false
                    $Psi.RedirectStandardInput = $true
                    $Psi.RedirectStandardOutput = $true
                    $Psi.RedirectStandardError = $true
                    $Psi.CreateNoWindow = $true
                    $DummyProc = [System.Diagnostics.Process]::Start($Psi)
                    $DummyProc.BeginErrorReadLine()
                    $Script:EXVSWorker = $DummyProc
                    $Script:EXVSWorkerSeq = 0

                    $Out = Invoke-EXVS -Mode text -Payload @{ text = "EOF_RECOVERED" }
                    ($Out -join "`n") | Should -Match "EOF_RECOVERED"
                    $Script:EXVSWorker | Should -BeNullOrEmpty
                }
            }
            finally {
                Stop-EXVSWorker -ErrorAction SilentlyContinue
                $env:NO_COLOR = $Prev
            }
        }
    }

    Context "Blueprint 14: EXVS 4.0 Polish" {
        It "Should preserve PWD, -Variables, and -ArgumentList in Invoke-SereneTask" {
            $PrevNoColor = $env:NO_COLOR
            $SubDir = Join-Path $TestDrive "task_wd"
            $null = New-Item -ItemType Directory -Path $SubDir -Force
            Push-Location -LiteralPath $SubDir
            try {
                $env:NO_COLOR = "1"
                $Actual = Invoke-SereneTask -Message "Ctx" -Variables @{ Prefix = "BP14" } -ArgumentList @("OK", 7) -Action {
                    param($status, $num)
                    "$Prefix|$status|$num|$((Get-Location).Path)"
                } -PassThru
                $Actual | Should -Be "BP14|OK|7|$SubDir"
            }
            finally {
                Pop-Location
                $env:NO_COLOR = $PrevNoColor
            }
        }

        It "Should reject invalid theme names and initialize valid Oh My Posh theme in Global scope" {
            InModuleScope "EmptyX.Theme" -Parameters @{ TempHome = $TestDrive } {
                $prevPrompt = if (Test-Path Function:\prompt) { (Get-Item Function:\prompt).ScriptBlock } else { $null }
                $fakeThemeDir = Join-Path $HOME '.config\emptyx'
                $createdThemeFile = $false
                $testThemeName = '__bp14_test_theme'
                $testThemeFile = Join-Path $fakeThemeDir "$testThemeName.omp.json"
                $poshConfigFile = Join-Path $fakeThemeDir 'posh-theme.json'
                $prevPoshCfg = if (Test-Path -LiteralPath $poshConfigFile) { Get-Content -LiteralPath $poshConfigFile -Raw } else { $null }

                function oh-my-posh {
                    "function prompt { 'BP14_OMP_PROMPT> ' }"
                }

                try {
                    Mock Write-Warning {}
                    Mock Write-Host {}
                    Mock Invoke-WebRequest {}

                    # 1. Path traversal must be rejected before download/write
                    Set-PoshTheme -ThemeName '../evil'
                    Should -Invoke Write-Warning -Times 1 -ParameterFilter { $Message -like '*Invalid Oh My Posh theme name*' }
                    Should -Invoke Invoke-WebRequest -Times 0 -Exactly

                    # 2. Valid theme must initialize prompt in Global scope
                    if (-not (Test-Path -LiteralPath $fakeThemeDir)) {
                        $null = New-Item -ItemType Directory -Path $fakeThemeDir -Force
                    }
                    if (-not (Test-Path -LiteralPath $testThemeFile)) {
                        Set-Content -LiteralPath $testThemeFile -Value '{}' -Encoding UTF8
                        $createdThemeFile = $true
                    }

                    Set-PoshTheme -ThemeName $testThemeName
                    (& (Get-Item Function:\prompt).ScriptBlock) | Should -Be 'BP14_OMP_PROMPT> '
                }
                finally {
                    if ($null -ne $prevPrompt) {
                        Set-Item -Path Function:\Global:prompt -Value $prevPrompt -Force
                    }
                    if ($createdThemeFile -and (Test-Path -LiteralPath $testThemeFile)) {
                        Remove-Item -LiteralPath $testThemeFile -Force -ErrorAction SilentlyContinue
                    }
                    if ($null -ne $prevPoshCfg) {
                        Set-Content -LiteralPath $poshConfigFile -Value $prevPoshCfg -NoNewline -Encoding UTF8
                    }
                    Remove-Item Function:\oh-my-posh -Force -ErrorAction SilentlyContinue
                }
            }
        }

        It "Should invoke python (not py) in Test-EXVSHealth" {
            InModuleScope "EmptyX.Theme" {
                Mock Write-SereneLog {}
                Mock Write-SereneRule {}
                $script:InvokedPython = $false
                function python {
                    $script:InvokedPython = $true
                    $global:LASTEXITCODE = 0
                }
                function py {
                    throw "Test-EXVSHealth must not invoke py.exe"
                }

                try {
                    $Report = Test-EXVSHealth
                    $script:InvokedPython | Should -BeTrue
                    $Report.Rich | Should -BeTrue
                }
                finally {
                    Remove-Item Function:\python -Force -ErrorAction SilentlyContinue
                    Remove-Item Function:\py -Force -ErrorAction SilentlyContinue
                }
            }
        }

        It "Should validate .svg/.html extension in Export-EXVSScreenshot" {
            { Export-EXVSScreenshot -Path "bad.txt" -Content @{ text = "x" } } | Should -Throw
        }

        It "Should escape Rich markup in Convert-EXVSTreeNode keys and values" {
            InModuleScope "EmptyX.Theme" {
                $Nodes = @(Convert-EXVSTreeNode -InputData @{ "[Key]" = "[Val]" })
                $Nodes[0] | Should -Be "[[Key]]: [dim][[Val]][/dim]"
            }
        }

        It "Should step back in Write-SereneWizard -AllowBack when select returns null" {
            InModuleScope "EmptyX.Theme" {
                Mock Write-SereneRule {}
                Mock Write-Host {}
                $global:__bp14WizIn = 0
                $global:__bp14WizCh = 0
                Mock Read-SereneInput {
                    $global:__bp14WizIn++
                    return "val-$($global:__bp14WizIn)"
                }
                Mock Read-SereneChoice {
                    $global:__bp14WizCh++
                    if ($global:__bp14WizCh -eq 1) { return $null }
                    return "ChoiceB"
                }

                try {
                    $Res = Write-SereneWizard -Title "BackTest" -AllowBack -Steps @(
                        @{ name = "step1"; message = "Step 1"; type = "input" },
                        @{ name = "step2"; message = "Step 2"; type = "select"; choices = @("ChoiceA", "ChoiceB") }
                    )

                    $Res.step1 | Should -Be "val-2"
                    $Res.step2 | Should -Be "ChoiceB"
                    $global:__bp14WizIn | Should -Be 2
                    $global:__bp14WizCh | Should -Be 2
                }
                finally {
                    Remove-Variable -Name __bp14WizIn, __bp14WizCh -Scope Global -ErrorAction SilentlyContinue
                }
            }
        }
    }

    Context "Blueprint 16 (Wave 2) Theme Persistence, Demo Fixes & Interactive Playground" {
        It "W2-A1: Should restore saved Theme.Palette from Get-EXConfig on module import" {
            $ModuleManifest = Join-Path $PSScriptRoot "..\EmptyX.Theme.psd1"
            $PrevEnvTheme = $env:EXVS_THEME
            try {
                Remove-Item Env:\EXVS_THEME -ErrorAction SilentlyContinue
                function global:Get-EXConfig {
                    param([string]$Key)
                    if ($Key -eq "Theme.Palette") { return "Nord" }
                    return $null
                }
                Import-Module $ModuleManifest -Force
                Get-SerenePaletteTheme | Should -Be "Nord"
                $env:EXVS_THEME | Should -Be "Nord"
            }
            finally {
                Remove-Item Function:\global:Get-EXConfig -ErrorAction SilentlyContinue
                if ($null -ne $PrevEnvTheme) {
                    $env:EXVS_THEME = $PrevEnvTheme
                }
                else {
                    Remove-Item Env:\EXVS_THEME -ErrorAction SilentlyContinue
                }
                Import-Module $ModuleManifest -Force
            }
        }

        It "W2-A1: Should fallback to Serene when saved Theme.Palette is invalid" {
            $ModuleManifest = Join-Path $PSScriptRoot "..\EmptyX.Theme.psd1"
            $PrevEnvTheme = $env:EXVS_THEME
            try {
                Remove-Item Env:\EXVS_THEME -ErrorAction SilentlyContinue
                function global:Get-EXConfig {
                    param([string]$Key)
                    if ($Key -eq "Theme.Palette") { return "NonExistentTheme999" }
                    return $null
                }
                Import-Module $ModuleManifest -Force
                Get-SerenePaletteTheme | Should -Be "Serene"
                $env:EXVS_THEME | Should -Be "Serene"
            }
            finally {
                Remove-Item Function:\global:Get-EXConfig -ErrorAction SilentlyContinue
                if ($null -ne $PrevEnvTheme) {
                    $env:EXVS_THEME = $PrevEnvTheme
                }
                else {
                    Remove-Item Env:\EXVS_THEME -ErrorAction SilentlyContinue
                }
                Import-Module $ModuleManifest -Force
            }
        }

        It "W2-A2: Should run Show-EXVSDemo -Feature Panel using Write-SereneMarkdown without ParameterBindingException" {
            InModuleScope "EmptyX.Theme" {
                Mock Write-SereneHeader {}
                Mock Write-SereneRule {}
                Mock Write-SereneBox {}
                Mock Write-SereneMarkdown {}
                Mock Write-Host {}
                Mock Start-Sleep {}

                { Show-EXVSDemo -Feature Panel } | Should -Not -Throw
                Should -Invoke Write-SereneMarkdown -Times 1 -Exactly
            }
        }

        It "W2-A2: Should pass -ParseMarkup to Write-SereneBox in Show-SereneDemo" {
            InModuleScope "EmptyX.Theme" {
                Mock Clear-Host {}
                Mock Write-SereneHeader {}
                Mock Write-SereneRule {}
                Mock Write-SereneTable {}
                Mock Write-SereneBox {}
                Mock Write-SereneList {}
                Mock Write-SereneChart {}
                Mock Write-SereneBreakdown {}
                Mock Write-SereneSpinner {}
                Mock Write-SereneProgress {}
                Mock Write-SereneStatus {}
                Mock Write-Host {}
                Mock Start-Sleep {}

                Show-SereneDemo
                Should -Invoke Write-SereneBox -Times 1 -ParameterFilter { $ParseMarkup -eq $true }
            }
        }

        It "W2-F3: Should support Show-EXVSDemo -Interactive and exit cleanly on Exit choice" {
            $Cmd = Get-Command Show-EXVSDemo
            $Cmd.Parameters.ContainsKey("Interactive") | Should -BeTrue

            InModuleScope "EmptyX.Theme" {
                Mock Clear-Host {}
                Mock Write-SereneHeader {}
                Mock Write-Host {}
                Mock Read-SereneChoice { return "Exit" }

                { Show-EXVSDemo -Interactive } | Should -Not -Throw
                Should -Invoke Read-SereneChoice -Times 1 -Exactly
            }
        }
    }
}
