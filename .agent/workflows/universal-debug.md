---
description: Debug errors and implement ROOT CAUSE fixes (Architectural Integrity).
---
# Workflow: Universal Debug (The Architect) 🛡️

**Goal:** Identify root causes and implement permanent structural fixes via deep reasoning. **NO PATCHING.**
**Iconography:** 󰅚 (Error), 🧠 (Reasoning), 󰄬 (Fix)

## Steps

### 0. Model Mode Check
// turbo
- **Check Model Tier**: Debugging requires deep reasoning. Follow **Model-Specific Protocols** (`.agent/rules/50-model-specific-protocols.md`):
  - 🔴 **Ultra-Strict** (Flash): MANDATORY `sequential-thinking` (min 6 thoughts) + `perplexity-ask` for .NET/PowerShell concepts
  - 🟡 **Moderate-Strict** (Pro): MANDATORY `sequential-thinking` for complex debugging
  - 🟢 **Guided** (Claude): Recommended for subtle bugs

### 1. Root Cause Analysis (The Investigation)
// turbo
- **Triage**: Analyze `$Error[0]` and **ScriptStackTrace**.
- **Lesson Recall**: Scan `.agent/lessons` for known traps.
- **Deep Reasoning**: Trigger `sequential-thinking` to FORMULATE A HYPOTHESIS.
    - *Constraint*: Do not interact with the code until you have a hypothesis.
- **External Verify**:
    - **Concepts**: Use `perplexity-ask` for obscure .NET behavior.
    - **Docs**: Use `puppeteer` to check Changelogs or Breaking Changes for specific libraries.
- **Isolate**: Create a reproduction script `Tests/Repro.Tests.ps1`.

### 2. The "Pipe Replacement" Strategy (No Patching)
- **Constraint**: If a fix requires refactoring a surrounding logic block to prevent similar future bugs, **Refactor it.**
- **Serene Standard**: Prioritize stability and readability over "minimal changes".
- **Design Review**: If the bug is UI-related, ensure the fix aligns with `universal-design`.

### 3. Implementation & Serenification
// turbo-all
- Apply the fix/refactor.
- **Traceability**: Add robust `try/catch` with `Write-SereneLog`.

### 4. Verification & Hardening
- Run `Repro.Tests.ps1`.
- Run all related unit tests.
- **Regression Check**: If this was a logic error, add a permanent Pester test to the suite.

### 5. Retrospective
- Present a "Root Cause Breakdown" using `Invoke-EXVS -Mode breakdown`.
- **Codify Wisdom**: If this bug was a "trap" or "architectural flaw", you MUST propose adding it to `.agent/lessons`.
