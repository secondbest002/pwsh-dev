---
priority: critical
description: Engineering Standard - PowerShell Coding & Architecture
---

# Protocol 10: PowerShell Standards

## 1. Testing
- Framework: Pester 5.
- Rule: No core logic changes without unit/integration tests in `Tests/Unit` or `Tests/Integration`.

## 2. Hybrid Architecture
- PowerShell: UI, validation, shell integration. Keep < 50 lines.
- Python: Core logic, API interaction, data processing.
- Bridge: Use `Invoke-XCore` passing compressed JSON.

## 3. EmptyX Visual (EXVS) (Render Only)
- Wrappers: Use `Invoke-EXVS` for TUI elements.
- Logging: Use `Write-SereneLog` internally. No raw `Write-Host`.
- Icons: NerdFonts (for user terminal rendering only).

## 4. Documentation
- Help: Public cmdlets MUST have comment-based help (`rhelp` compatible).
- Manifest: Keep `brain_manifest.json` updated with skills/protocols.
