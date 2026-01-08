---
description: Zero-Trust Security Audit and Vulnerability Scanning
---
# Workflow: Universal Audit (The Inspector) 🕵️

**Goal:** Generate health scorecards and ensure module compliance.
**Iconography:**  (Audit),  (Score), 󰒙 (Compliance)

## Steps

### 1. Static Security & Linting
// turbo
- **PSSA**: Run `Invoke-ScriptAnalyzer -Path . -Recurse -CustomRulePath .agent/protocols/engineering/Sentinel.psm1`.
- **Security Check**: Scan for hardcoded secrets or unsafe `Invoke-Expression`.
- **Deep Scan**: Use `sequential-thinking` to review any `Invoke-Expression` or `[ScriptBlock]::Create` calls for injection risks.

### 2. Modern Vulnerability Check
- **External Audit**: Use `perplexity-ask` to check if key dependencies or patterns (e.g., specific .NET classes) have known recent vulnerabilities.
    - *Prompt*: "Are there any known security risks with [ClassName] in PowerShell?"

### 3. Manifest & Structure
- **Validations**: Check `.psd1` for explicit exports and proper versioning.
- **Role Alignment**: Ensure Public/Private separation is honored.

### 4. Dynamic Health (Testing)
- Run the Pester suite.
- Calculate **Health Score (0-100)** based on linting errors, test coverage, and design alignment.

### 5. Persisting Results & Reporting
// turbo-all
1. **Detailed Log**: Generate `Docs/History/AUDIT_YYYYMMDD_HHMM.md.resolved` containing full PSSA and Pester results.
2. **Summary Artifact**: Create a `walkthrough.md` or a dedicated `audit_report.md` artifact (simple and non-technical summary).
3. **Visual Feedback**: Use `Invoke-EXVS -Mode breakdown` in the terminal for a quick scorecard view.

---
> [!TIP]
> **Analogi Laporan**: Seperti ringkasan kondisi mobil dari bengkel (Artifact) yang memberitahu Anda "Mobil Aman", sementara detail teknis tentang baut mana yang kendur tersimpan di catatan teknisi (Docs/History).
