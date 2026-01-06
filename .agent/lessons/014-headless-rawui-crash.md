# Lesson 014: The Headless RawUI Trap 👻

## The Trap
Attempting to access or modify `$Host.UI.RawUI` properties (like `CursorPosition`, `WindowSize`, or `BufferCell`) inside a module or test script without guarding it.

```powershell
# ❌ BAD: Crashes in CI/CD, Pester, or Background Jobs
$Host.UI.RawUI.CursorPosition = @{X=0;Y=0}
```

## The Impact
- **CI/CD Failures**: Automated pipelines run in headless modes where `RawUI` handles do not exist.
- **Pester Crashes**: Pester 5 runs in a separate runspace/container that may not emulate a full console host.
- **Background Jobs**: `Start-Job` has no interactive host.

## The Solution
Always wrap UI manipulations in a `try/catch` block or check for host interactivity.

```powershell
# ✅ GOOD: Safe Degradation
try {
    if ($Host.UI.RawUI) {
        $Host.UI.RawUI.CursorPosition = @{X=0;Y=0}
    }
}
catch {
    # Silently ignore UI errors in headless mode
    Write-Verbose "Headless mode detected, skipping UI update."
}
```

## The Why
PowerShell's host model (`PSHost`) varies wildly. `ConsoleHost` (powershell.exe) has `RawUI`, but `DefaultHost` (background jobs) or VSCode's host might not implement it fully. Assuming it exists leads to `SetValueInvocationException`.
