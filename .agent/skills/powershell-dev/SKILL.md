---
name: powershell-dev
description: Use when writing, refactoring, or testing PowerShell code. Enforces Protocol 10 (Standards), EXVS aesthetics, and Pester 5 testing requirements.
---

# PowerShell Development Standards

## 1. Testing Standards (Mandatory)
- **Framework**: **Pester 5** is mandatory.
- **Syntax**: Use `It` blocks, `Mock` for dependencies, and `Should` assertions.
- **Coverage**: Critical paths MUST have integration tests.
- **File Location**: `Tests/Unit` and `Tests/Integration`.

### Pester 5 Example
```powershell
Describe "Get-User" {
    Context "When user exists" {
        It "Should return the user object" {
            Mock Get-ADUser { [PSCustomObject]@{ Name = 'Test' } }
            $result = Get-User -Name 'Test'
            $result.Name | Should -Be 'Test'
        }
    }
}
```

## 2. Architectural Standards

### Scaffolding Pattern
- **Enterprise/Serene Pattern**:
  - `Public/`: Exposed API functions.
  - `Private/`: Internal helper functions.
  - `Classes/`: Typed objects (if needed).
  - `Enums/`: Enumerations.

### Code Quality
- **Naming**: Strict `Verb-Noun` format (e.g., `Get-SereneUser`, not `RetrieveUser`).
- **Variables**: Descriptive names (`$Path` vs `$p`).
- **Error Handling**: No `traps`. Use `try/catch` with `throw` for critical errors.

## 3. Aesthetic Standards (EXVS)

### Visual Output
- **Banned**: `Write-Host` (Use `Write-SereneLog` or EXVS wrappers).
- **Engine**: Integrate `Invoke-EXVS` for all TUI elements.
- **Theme**: "Serene" (Pastels, breathable whitespace).
- **Icons**: NerdFonts mandatory.

### EXVS Example
```powershell
# BAD
Write-Host "Downloading file..." -ForegroundColor Green

# GOOD
Invoke-EXVS -Type 'progress' -Message "Downloading file..." -Percent 45
```

## 4. Safety Protocols
- **No Silent Failures**: Always handle errors visible to the user.
- **Interactive Check**: Use `ShouldProcess` for destructive actions.
- **Pathing**: Use `$PSScriptRoot` for relative paths, never hardcode `C:\`.

## 5. Documentation
- **Comment-Based Help**: Mandatory for all Public functions (`.SYNOPSIS`, `.DESCRIPTION`, `.EXAMPLE`).
- **Manifest**: maintain `.psd1` exports carefully.

> [!IMPORTANT]
> If you are writing PowerShell, you MUST follow these standards. Violations will be rejected by the Quality Gate.
