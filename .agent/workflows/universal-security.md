---
description: Zero-Trust Security Audit and Vulnerability Scanning
---
# Workflow: Security Audit (The Sentinel)

**Persona:** InfoSec Engineer
**Goal:** Harden code against injection, secret leakage, and scope escalation.
**Iconography:** 󰒓 (Safe), 󰅚 (Threat), 󰒙 (Shield)

## Steps

### 1. Static Security Scan (SAST)
// turbo
- **Specific PSSA Rules**:
  ```powershell
  $Rules = @(
      "PSAvoidUsingInvokeExpression",
      "PSAvoidUsingPlainTextForPassword",
      "PSAvoidGlobalVars",
      "PSAvoidUsingWriteHost"
  )
  Invoke-ScriptAnalyzer -Path . -IncludeRule $Rules -Severity Warning, Error
  ```
- **Secret Scanning**: `grep` for strings: `apikey`, `token`, `password`, `secret`, `access_key`.

### 2. Injection & Scope Audit
- **Manual Review**: 
  - Look for user input passed to `Invoke-Expression` or `Start-Process`.
  - Check for `$Global:` variable usage (prefer `$Script:` or `Private`).
  - Verify `[CmdletBinding(PositionalBinding=$false)]` usage to prevent argument hijacking.

### 3. Hardening Execution
- **Refactoring**: 
  - Replace `Invoke-Expression` with the Call Operator `&`.
  - Move hardcoded secrets to placeholders (e.g., `$env:MY_SECRET`).
- **Permissions**: Ensure module doesn't require Admin privileges unless documented.

### 4. Sentinel Report
- Generate `SECURITY_REPORT.md`.
- Use `Invoke-EXVS -Mode tree` to show the security hierarchy of the module.
- Use `Invoke-EXVS -Mode panel` to display critical findings in **Dusty Rose** (`#bf616a`) if urgent.

### 5. Verification
- Run `Invoke-ScriptAnalyzer` one last time.
- Final manual check: "Could an attacker inject code into this parameter?"
