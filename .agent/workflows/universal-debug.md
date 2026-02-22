---
description: Debug errors and implement ROOT CAUSE fixes using Cortex Reasoning.
---
# Workflow: Universal Debug (The Cortex)

**Goal:** Identify root causes and implement permanent structural fixes via deep structured reasoning. NO PATCHING.

## Steps

### 1. Cortex Initialization (Triage)
- Triage: Analyze `$Error[0]` and ScriptStackTrace.
- Constraints: Do not touch code yet. Use Pester to verify.

### 2. Hypothesis Generation (Divergence)
- Recall: Use `Get-LessonContext` to find relevant traps.
- Research: Use `perplexity-ask` for obscure .NET/PowerShell behavior.
- Generate Options: List multiple hypotheses.

### 3. Critical Analysis (Convergence)
- Evaluate Options: Score each hypothesis based on evidence.
- Commit Strategy: Select the winning hypothesis to investigate.

### 4. Isolation & Reproduction
- Repro: Create `Tests/Lab/Repro.Tests.ps1`.
- Run: Validate the failure before fixing.

### 5. Implementation (The Fix)
- Refactor: Apply the fix defined in the strategy.
- Rule: If bug requires refactoring block > 20 lines, refactor it. Do not patch.
- Traceability: Add validation and `Write-SereneLog`.

### 6. Verification
- Use Pester or `/universal-test` to verify fix.
- Codify: If new trap, add to `.agent/lessons`.
