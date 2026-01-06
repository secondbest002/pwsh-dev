# Lesson 012: Headless UI Safety 👻

## The Trap
PowerShell scripts often assume they are running in an interactive console window with valid buffers.
However, in **Headless Environments** (CI/CD pipelines, VSCode Background Tasks, `pwsh -NonInteractive`, or Scheduled Tasks), accessing UI elements causes fatal crashes or ugly errors.

### Common Offenders
1.  **Cursor Manipulation**: `$Host.UI.RawUI.CursorPosition = ...`
    *   *Error*: `SetValueInvocationException: The handle is invalid.`
2.  **Window Sizing**: `$Host.UI.RawUI.WindowSize = ...`
3.  **Transcripts**: `Start-Transcript` (sometimes fails if output path is locked or Stdout is redirected).
4.  **Interactive Prompts**: `Read-Host` (hangs forever or fails).

## The Solution
Always wrap UI-dependent logic in `try/catch` blocks or check for interactivity.

### Pattern: The Silent Wrapper
```powershell
try {
    # Attempt to reset cursor
    $Host.UI.RawUI.CursorPosition = @{X=0; Y=0}
}
catch {
    # Silent failure in headless modes
    Write-Verbose "UI operation skipped: $_"
}
```

### Pattern: The Profile Guard
In verification scripts or tests, use `-NoProfile` to avoid loading `Microsoft.PowerShell_profile.ps1` which usually contains heavy UI setup.
```powershell
pwsh -NoProfile -File ./Verify-Script.ps1
```

## The Why
A script should degrade gracefully. If it can't move the cursor, it should just print the text linearly. It should **never crash** just because it lacks a window handle.
"The Architect builds for the console, but respects the void."
