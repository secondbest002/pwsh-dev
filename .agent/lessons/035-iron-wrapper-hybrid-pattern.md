# Lesson 035: The Iron Wrapper Hybrid Pattern

## The Trap
In Hybrid Modules (PowerShell Wrapper + Python Core), the boundary is often fragile. Common issues include:
- Inconsistent data types being passed to Python (causing `AttributeError` or `JSONDecodeError`).
- Loss of "PowerShell-Native" feel (missing pipeline support, missing verbose output).
- Fragile error handling where Python crashes are swallowed or presented poorly to the user.

## The Solution
Implement the **Iron Wrapper** standard for all public cmdlets:
1.  **Strict Validation**: Use `[ValidateNotNullOrEmpty()]`, `[ValidateSet()]`, and strong typing `[string]` in the parameter block to catch errors *before* the bridge.
2.  **Mandatory CmdletBinding**: Always use `[CmdletBinding()]` to enable `-Verbose`, `-Debug`, and `-ErrorAction`.
3.  **Pipeline Support**: Ensure wrappers accept `ValueFromPipeline = $true` to allow idiomatic PowerShell usage.
4.  **JSON Compression**: Use `ConvertTo-Json -Compress` for the bridge payload to minimize encoding issues.
5.  **Catch & Wrap**: Always wrap `Invoke-XCore` in a `try/catch` and throw clean, high-level errors.

## The Why
Standardizing the bridge reduces "Integration Friction". It ensures that while Python does the heavy lifting, the user interaction remains 100% consistent with PowerShell ecosystem expectations.
