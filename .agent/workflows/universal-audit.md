---
description: Zero-Trust Security Audit and Vulnerability Scanning
---
# Workflow: Universal Audit (The Inspector) 🕵️

**Goal:** Generate health scorecards, ensure module compliance, and harden code against vulnerabilities.
**Philosophy:** Efficiency First. No TUI overhead. Plain text/markdown reporting.

## Steps

### 1. Static Security & Linting (SAST)
// turbo
- **PSSA Execution**:
  ```powershell
  $Rules = @(
      "PSAvoidUsingInvokeExpression",
      "PSAvoidUsingPlainTextForPassword",
      "PSAvoidGlobalVars",
      "PSAvoidUsingWriteHost"
  )
  # Include Sentinel rules if available
  if (Test-Path .agent/protocols/engineering/Sentinel.psm1) {
      Invoke-ScriptAnalyzer -Path . -Recurse -CustomRulePath .agent/protocols/engineering/Sentinel.psm1
  } else {
      Invoke-ScriptAnalyzer -Path . -IncludeRule $Rules -Severity Warning, Error
  }
  ```
- **Secret Scanning**: `grep` (or `Select-String`) for: `apikey`, `token`, `password`, `secret`, `access_key`.

### 2. Deep Security Scan
- **Injection Audit**:
  - Review `Invoke-Expression` or `Start-Process` calls with user input.
  - Verify `[ScriptBlock]::Create` usage.
- **Scope Audit**:
  - Check for `$Global:` variable usage.
  - Verify `[CmdletBinding(PositionalBinding=$false)]` to prevent argument hijacking.
- **External Vulnerability Check**:
  - Use `perplexity-ask` to check key dependencies for known CVEs.

### 3. Manifest & Structure
- **Validations**: Check `.psd1` for explicit exports and proper versioning.
- **Role Alignment**: Ensure Public/Private separation is honored.

### 4. Dynamic Health (Testing)
- Run `Invoke-Pester -Output Detailed`.
- Calculate Health Score based on:
  - PSSA Errors (0 allowed)
  - Pester Failures (0 allowed)
  - Code Coverage (> 80% preferred)

### 5. Persisting Results & Reporting
// turbo-all
1. **Detailed Log**: Generate `Docs/History/AUDIT_YYYYMMDD_HHMM.md` containing full results.
2. **Summary Artifact**: Create a `walkthrough.md` or `audit_report.md` with a simple summary table:

```markdown
# Audit Summary
- Date: [Date]
- PSSA Issues: [Count]
- Test Failures: [Count]
- Security Risks: [Count]
- Status: [PASS/FAIL]
```
