# Lesson 013: Internal Testing Strategy 🕵️

## The Trap
When building robust modules using the **Private/Public** folder structure, many critical logic functions are `Internal` (not exported via `Export-ModuleMember`).
Standard users should not see them, but **Agentic Developers** MUST verify them.
Trying to test them via `Import-Module` fails because they are invisible to the test scope.

### The Symptom
```text
The term 'Get-InternalLogic' is not recognized as a name of a cmdlet...
```
*(Even though the file exists in the Internal folder)*

## The Solution
Use **Dot-Sourcing** to inject internal files directly into the Test Scope, bypassing the Module Manifest boundaries.

### Pattern: The White-Box Injection
In your `Verify-XXX.ps1` or Pester `BeforeAll`:

```powershell
# 1. Standard API Import (for public functions)
Import-Module "$PSScriptRoot\..\MyModule.psd1" -Force

# 2. INTERNAL INJECTION (for private helpers)
. "$PSScriptRoot\..\Internal\HiddenLogic.ps1"
. "$PSScriptRoot\..\Internal\BackendEngine.ps1"

# 3. Now you can test the hidden logic
$Result = Get-InternalLogic -Param "Secret"
```

## The Why
*   **Encapsulation**: We keep the public API clean for users.
*   **Verification**: We ensure the engine under the hood works perfectly before putting the shiny cover on it.
*   **Isolation**: Testing internal functions in isolation is easier than debugging a giant public command that calls them.
