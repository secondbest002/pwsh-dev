---
name: powershell-dev
description: Use when writing, refactoring, or testing PowerShell code. Enforces Protocol 10 (Standards), Protocol 11 (Architectural), and EmptyX Visual (EXVS) aesthetics.
---

# PowerShell Development Standards (EmptyX Ecosystem)

## 1. Testing Standards (Protocol 10 - Mandatory)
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

## 2. Hybrid Core Architecture (Protocol 11)

### The Core Concept
- **Thin Wrapper (PowerShell)**: User interface, shell integration, parameter validation.
- **Logic Core (Python)**: Heavy lifting, API interaction, complex processing.
- **Rule**: Any logic requiring complex data structures or modern API interaction **MUST** be in Python.
- **Complexity Threshold**: If a PowerShell function exceeds 50 lines of logic, refactor into the Python core.

### Standardized Directory Structure
```
ModuleRoot/
├── .agent/              # Agent Workflows & Skills
├── .gemini/             # AppData & Context
├── bin/                 # External binaries (ffmpeg, yt-dlp)
├── core/                # Python Logic Core (Standard name)
│   ├── engines/         # Specialized logic units
│   ├── utils/           # Shared Python utilities
│   └── main.py          # Python entry point
├── Public/              # PS User Cmdlets (Thin Wrappers)
├── Private/             # PS Internal Helpers (The Bridge)
├── Tests/               # Hybrid Test Suite (Pester + Pytest)
└── README.md            # SOTA Documentation
```

### The Bridge Interface (PowerShell -> Python)
Standardize the bridge to prevent failures:
- **JSON First**: Pass data as compressed JSON payloads.
- **Error Reliability**: Always wrap `Invoke-XCore` (or equivalent) in `try/catch`.
- **Statelessness**: PowerShell should be stateless; it passes input and renders output.

```powershell
$Payload = @{ command = 'sync'; data = $Data } | ConvertTo-Json -Compress
try {
    $Result = Invoke-ProjectCore -Payload $Payload
    return $Result | ConvertFrom-Json
} catch {
    throw "Bridge Failure: $($_.Exception.Message)"
}
```

## 3. Aesthetic Standards (EmptyX Visual - EXVS)
- **Engine**: Integrate `Invoke-EXVS` for all TUI elements.
- **Banned**: Raw `Write-Host` (Use `Write-SereneLog` or EXVS wrappers).
- **Python UX**: Python core MUST return JSON data; rendering is handled by PowerShell/Rich via EXVS.
- **Visual Hierarchy**: Use formatting (Bold, Italic, Dim) and NerdFont icons.

## 4. Quality Gate Hierarchy
1. **L1: Static Audit**: Linting (PSScriptAnalyzer, Ruff) + Bridge Verification.
2. **L2: Unit**: Functional tests (Pester, Pytest).
3. **L3: Audit**: Full security and architectural audit before release.

## 5. Implementation Artifacts
Every major change must be documented in the brain directory:
- `implementation_plan.md`: The "What" and "How".
- `walkthrough.md`: The "Proof" and "Results".
- `task.md`: The active progress tracker.

> [!IMPORTANT]
> All code in the EmptyX ecosystem MUST follow these standards. Violations will be rejected.
