---
description: Create and run high-coverage Pester 5 tests.
---
# Workflow: Universal Test (The Hammer) 🔨

**Goal:** Ensure logic correctness and architectural integrity via rigorous Pester 5 testing.
**Iconography:** 🔨 (Hammer), 🧪 (Test), 🛡️ (Shield)

## Steps

### 1. Strategy & Scaffolding
- **Unit vs Integration**: Decide the scope.
- **File Creation**: Generate `Tests/[Name].Tests.ps1`.
- **Syntax**: Use **Pester 5** (Discovery-Optimized).
    ```powershell
    BeforeAll { . $PSScriptRoot/../Public/MyFunction.ps1 }
    Describe "MyFunction" {
        Context "When input is valid" {
            It "Should return expected object" { ... }
        }
    }
    ```

### 2. Mocking Strategy (The Simulator)
- **Dependency Isolation**: NEVER call real external APIs (GitHub, Azure, etc.) in Unit Tests.
- **Mock Syntax**:
    ```powershell
    Mock Invoke-RestMethod -MockWith { return @{ status = 'ok' } }
    ```
- **Module Mocking**: usage of `-ModuleName` is required when mocking functions inside a module scope.

### 3. Execution (The Strike)
// turbo
- **Run**: `Invoke-Pester -Path ./Tests/[Name].Tests.ps1 -Output Detailed`.
- **Analyze**: Look for "Red" failures. Read the stack trace.

### 4. Coverage Analysis
- **Goal**: Target > 85% Code Coverage for critical logic.
- **Action**: Use `Invoke-Pester -CodeCoverage path/to/file.ps1`.

### 5. Regression Guarding
- If this test was triggered by a bug (see `universal-debug`):
    - Ensure the test *fails* without the fix (Red).
    - Ensure the test *passes* with the fix (Green).
    - **Mark as Regression Test** in comments.

---
> "Untested code is just a rumor."
