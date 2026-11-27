# Tests/Unit/LeakGallery.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  LeakGallery Specialist Engine Unit & Interface Tests (Pester 5)             ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $ModuleRoot = Resolve-Path "$PSScriptRoot/../../"
    Import-Module $ModuleRoot.Path -Force
}

Describe "LeakGallery :: Command Discovery & Aliases" {
    It "Should export Get-LeakGallery cmdlet" {
        $Cmd = Get-Command Get-LeakGallery -ErrorAction SilentlyContinue
        $Cmd | Should -Not -BeNullOrEmpty
        $Cmd.CommandType.ToString() | Should -Be "Function"
    }

    It "Should have 'leakgallery' alias pointing to Get-LeakGallery" {
        $Alias = Get-Alias leakgallery -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Get-LeakGallery"
    }

    It "Should have 'lg' short alias pointing to Get-LeakGallery" {
        $Alias = Get-Alias lg -ErrorAction SilentlyContinue
        $Alias | Should -Not -BeNullOrEmpty
        $Alias.Definition | Should -Be "Get-LeakGallery"
    }

    It "Should have registered 'LeakGallery' in DL engines" {
        $Engine = Get-DLEngine -Name "LeakGallery" -ErrorAction SilentlyContinue
        $Engine | Should -Not -BeNullOrEmpty
        $Engine.Handler | Should -Be "Get-LeakGallery"
    }
}

Describe "LeakGallery :: Parameter Validation" {
    It "Should accept valid media types" {
        $Cmd = Get-Command Get-LeakGallery
        $TypeParam = $Cmd.Parameters["Type"]
        $TypeParam | Should -Not -BeNullOrEmpty
        $ValidateSet = $TypeParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        $ValidateSet.ValidValues | Should -Contain "All"
        $ValidateSet.ValidValues | Should -Contain "Photos"
        $ValidateSet.ValidValues | Should -Contain "Videos"
    }

    It "Should accept valid sort values" {
        $Cmd = Get-Command Get-LeakGallery
        $SortParam = $Cmd.Parameters["Sort"]
        $SortParam | Should -Not -BeNullOrEmpty
        $ValidateSet = $SortParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        $ValidateSet.ValidValues | Should -Contain "MostRecent"
        $ValidateSet.ValidValues | Should -Contain "MostViewed"
        $ValidateSet.ValidValues | Should -Contain "MostLiked"
    }

    It "Should support pipeline parameter sets" {
        $Cmd = Get-Command Get-LeakGallery
        $TargetParam = $Cmd.Parameters["Target"]
        $ParamAttr = $TargetParam.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $ParamAttr.ValueFromPipeline | Should -Contain $true
    }
}

Describe "LeakGallery :: Python Engine Integrity" {
    It "Should locate Python script and execute --help with exit code 0" {
        $PythonVenv = Join-Path $ModuleRoot "Private/Resources/Python/.venv/Scripts/python.exe"
        $EngineScript = Join-Path $ModuleRoot "Private/Engines/LeakGallery/leakgallery_engine.py"

        Test-Path $PythonVenv | Should -BeTrue
        Test-Path $EngineScript | Should -BeTrue

        $HelpOutput = & $PythonVenv $EngineScript --help
        $LASTEXITCODE | Should -Be 0
        ($HelpOutput -join "`n") | Should -Match "LeakGallery Specialist Media Acquisition Engine"
    }
}
