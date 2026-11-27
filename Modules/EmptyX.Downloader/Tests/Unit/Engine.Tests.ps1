# Tests/Unit/Engine.Tests.ps1
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  Engine Registry Unit Tests (Mocked)                                         ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

BeforeAll {
    $ModuleRoot = "$PSScriptRoot/../../"
    . "$ModuleRoot/Private/Core/Registry.ps1"
    
    # Mock external events
    function Publish-EXEvent { }
    function New-EXError { param($Message) return $Message }
}

Describe "Registry :: Register-DLEngine" {
    BeforeEach {
        # Reset Registry
        $Script:DLEngines = @{}
    }

    It "Should register a new engine correctly" {
        Register-DLEngine -Name "TestEngine" -Domains @("test.com") -Handler "Invoke-Test"
        
        $Script:DLEngines.Count | Should -Be 1
        $Script:DLEngines["TestEngine"].Domains | Should -Contain "test.com"
    }

    It "Should overwrite existing engine with same name" {
        Register-DLEngine -Name "TestOw" -Domains @("v1.com") -Handler "Invoke-V1"
        Register-DLEngine -Name "TestOw" -Domains @("v2.com") -Handler "Invoke-V2"

        $Script:DLEngines["TestOw"].Domains | Should -Contain "v2.com"
        $Script:DLEngines["TestOw"].Handler | Should -Be "Invoke-V2"
    }
}

Describe "Registry :: Get-DLEngine" {
    BeforeAll {
        $Script:DLEngines = @{}
        Register-DLEngine -Name "MissAV" -Domains @("missav.com", "missav.ai") -Handler "Get-MissAV"
        Register-DLEngine -Name "Instagram" -Domains @("instagram.com") -Handler "Get-Instagram"
    }

    It "Should find engine by exact domain match" {
        $Engine = Get-DLEngine -Url "https://instagram.com/p/123"
        $Engine.Name | Should -Be "Instagram"
    }

    It "Should find engine by subdomain match" {
        $Engine = Get-DLEngine -Url "https://cdn.missav.com/ssis-123"
        $Engine.Name | Should -Be "MissAV"
    }

    It "Should return null for unknown domain" {
        $Engine = Get-DLEngine -Url "https://unknown.com/video"
        $Engine | Should -BeNullOrEmpty
    }

    It "Should handle www prefix correctly" {
        $Engine = Get-DLEngine -Url "https://www.missav.com/ssis-123"
        $Engine.Name | Should -Be "MissAV"
    }
}

Describe "Registry :: Invoke-DLEngine" {
    It "Should invoke the handler" {
        # Define a test handler in current scope
        function Invoke-MockHandler { param($Url) return "Invoked: $Url" }
        
        Register-DLEngine -Name "Mock" -Domains @("mock.com") -Handler "Invoke-MockHandler"
        
        $Result = Invoke-DLEngine -Url "https://mock.com/test"
        $Result | Should -Be "Invoked: https://mock.com/test"
    }

    It "Should throw if no engine found" {
        { Invoke-DLEngine -Url "https://nowhere.com" } | Should -Throw
    }
}
