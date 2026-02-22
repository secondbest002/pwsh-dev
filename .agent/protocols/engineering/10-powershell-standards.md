---
priority: critical
description: Engineering Standard - PowerShell Coding & Architecture
---

# Protocol 10: PowerShell Standards 🛡️

## 1. Testing (Mandatory)
- **Framework**: Pester 5.
- **Rule**: No core logic changes without validating via unit or integration tests.
- **Location**: `Tests/Unit` and `Tests/Integration`.

## 2. Hybrid Architecture (Thin Wrapper)
- **PowerShell**: Handles UI, validation, and shell integration (< 50 lines per function where possible).
- **Python**: Handles heavy logic, API interaction, and data processing.
- **The Bridge**: Use `Invoke-XCore` and pass compressed JSON to maintain speed and reliability.

## 3. EmptyX Visual (EXVS)
- **Wrappers**: Use `Invoke-EXVS` for all TUI elements (Tables, Lists, Progress).
- **Logging**: Use `Write-SereneLog` for internal tracing; avoid raw `Write-Host`.
- **Icons**: Use NerdFonts (e.g.,  for folders, 󰈚 for files).

## 4. Documentation
- **Help**: Every public cmdlet MUST have comment-based help compatible with `rhelp`.
- **Manifest**: Keep `brain_manifest.json` updated with all new skills and protocols.
