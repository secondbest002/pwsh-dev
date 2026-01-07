# Lesson 026: SuppressMessageAttribute Placement

## The Trap

Placing `[Diagnostics.CodeAnalysis.SuppressMessageAttribute]` (or similar attributes) **outside** the function definition, before the `function` keyword:

```powershell
# ❌ WRONG - Attribute outside function
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
function Download-Something {
    param(...)
}
```

This causes:
- Parser errors: "Unexpected attribute 'Diagnostics.CodeAnalysis.SuppressMessageAttribute'"
- Module fails to load entirely
- Error appears at module import, not at function call (confusing!)

## The Solution

In PowerShell, function attributes MUST be placed **inside** the function body, typically decorating the `param()` block:

```powershell
# ✅ CORRECT - Attribute inside function
function Download-Something {
    <#
    .SYNOPSIS
        Downloads something.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '')]
    [CmdletBinding()]
    param(
        [string]$Url
    )
    # ... function body
}
```

## The Why

PowerShell module loaders parse script files line-by-line. An attribute "floating" outside a function has no target to attach to — the parser doesn't know what you're trying to suppress.

**C# vs PowerShell**:
- In C#, `[Attribute]` directly precedes the method signature on the same "level"
- In PowerShell, the `function` keyword starts a new scope; attributes go **inside** that scope

*Analogy*: It's like putting a "Do Not Disturb" sign outside the hotel, instead of on your room door — nobody knows which room it's supposed to apply to!

## Quick Reference

| Attribute Type | Correct Placement |
|:---|:---|
| `[SuppressMessageAttribute]` | Inside function, before `[CmdletBinding()]` |
| `[CmdletBinding()]` | Inside function, before `param()` |
| `[OutputType()]` | Inside function, before `[CmdletBinding()]` |

## Files Affected in This Session

- `Public/Search-LibrarianDocs.ps1`
- `Public/Ask-Librarian.ps1`
- `Internal/LibrarianBrain.ps1`

---

*Discovered*: 2026-01-07 during Librarian Intelligence testing
