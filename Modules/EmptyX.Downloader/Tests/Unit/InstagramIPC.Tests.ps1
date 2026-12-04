Describe "Blueprint 17 (W3-A3): Get-Instagram IPC Temp File Isolation" {
    It "Uses New-DLTempJsonPath and has zero calls to [System.IO.Path]::GetTempFileName()" {
        $ScriptPath = Join-Path $PSScriptRoot "..\..\Public\Get-Instagram.ps1"
        $Content = Get-Content -LiteralPath $ScriptPath -Raw -Encoding UTF8

        $Content | Should -Match 'New-DLTempJsonPath\s+-Prefix\s+["'']ig["'']'
        $Content | Should -Not -Match 'GetTempFileName\s*\('
    }
}
