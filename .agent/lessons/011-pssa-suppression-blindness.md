# Lesson 011: Linting Suppression Blindness 󰈈

## The Problem
Extensive use of `SuppressMessage` attributes in code can hide new technical debt. If a developer suppresses a warning for a legitimate reason but later adds a *new* violation in the same scope, the linter will remain silent because the entire scope is already "ignored."

## The Analogy
Wearing tinted glasses to block the sun. It works great, but eventually, as the sun goes down, you forget to take them off and trip over a rock because you can't see the shadows anymore.

## Serene Solution
1. **Targeted Suppression**: Only suppress messages at the most granular level possible (e.g., a specific variable or a single small function).
2. **Manual Audit Cycles**: Periodically run a "Naked Scan" (ignoring all suppressions) or use `grep` for "high-risk" keywords like `Write-Host` or `Invoke-Expression`.
3. **Documentation**: Every suppression MUST have a justification comment explaining *why* it is necessary and when it should be reviewed.

---
> "Do not hide the light; just dim the glare where necessary."
