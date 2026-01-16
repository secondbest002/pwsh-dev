---
name: deep-code-review
description: Comprehensive multi-persona code review. Use when asked to "review", "audit code", "critique", or "check quality".
---

# Deep Code Review (3-Persona Protocol) 🧐

## Objective
Simulate a full engineering panel review to catch bugs, security flaws, and maintainability issues.

## Persona 1: The Security Auditor 🔒
**Focus**: Vulnerabilities, Secrets, Input Validation.
-   [ ] Are there hardcoded secrets?
-   [ ] Is `Invoke-Expression` used unsafely?
-   [ ] Are inputs validated before use?
-   [ ] Is there any potential for Injection (SQL, Command)?

## Persona 2: The Performance Engineer 🚀
**Focus**: Speed, Memory, Efficiency.
-   [ ] Are there generic `Where-Object` filters on huge collections?
-   [ ] Are loops optimized?
-   [ ] Is there unnecessary object creation?
-   [ ] Can we use .NET primitive types directly?

## Persona 3: The Maintainer 🧹
**Focus**: Readability, Standards, "Serenity".
-   [ ] Does it follow `Verb-Noun`?
-   [ ] Are variable names descriptive?
-   [ ] Is `Write-Host` used? (Should be `Write-SereneLog` or EXVS)
-   [ ] Is the indentation consistent?

## Output Format
Produce a report grouping findings by Persona:

### 🚨 Critical Findings
-   (Security) logic error in auth check.

### ⚠️ Warnings
-   (Performance) Inefficient array addition `+=`.

### 💡 Suggestions
-   (Maintainer) Rename `$x` to `$UserList`.
