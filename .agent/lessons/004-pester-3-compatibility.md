# Lesson 004: Pester 3 Compatibility & Mocking Scopes

## Context
While adding unit tests for `EmptyX.Config`, we encountered failures because the environment was running **Pester 3.4.0** (common in older/default Windows installs) rather than Pester 5.

## The Problem
1.  **Syntax Errors**: Pester 3 does not support `BeforeAll`, `AfterAll`, or the `Should -Be` syntax (it uses `Should Be`).
2.  **Mocking Failures**: Mocks defined in the test script were not being picked up by internal module functions (e.g., `Get-SecretStore` calling `Test-Path`).

## The Solution
1.  **Use `InModuleScope`**: To mock internal calls or commands used *inside* the module, the test `Context` or `It` block must be wrapped in `InModuleScope "ModuleName"`.
    ```powershell
    InModuleScope "EmptyX.Config" {
        Mock Test-Path { return $true }
        # ...
    }
    ```
2.  **Avoid Pester 5 Features**:
    -   Remove `BeforeAll` block; put setup at the top of the script.
    -   Use `Should Be` instead of `Should -Be`.
    -   Chain `Split-Path` instead of using multiple switches (`Split-Path -Parent -Parent` fails in older PS/Pester contexts).

## Prevention
-   Always check `$PSVersionTable` and `Get-Module Pester` version.
-   Default to Pester 3/4 compatible syntax unless Pester 5 is explicitly enforced by `Bootstrap.ps1`.
