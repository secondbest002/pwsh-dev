---
description: Debug errors and implement ROOT CAUSE fixes using Cortex Reasoning.
---
# Workflow: Universal Debug (The Cortex) 🧠

**Goal:** Identify root causes and implement permanent structural fixes via deep structured reasoning. **NO PATCHING.**
**Iconography:** 󰅚 (Error), 🧠 (Cortex), 󰄬 (Fix)

## Steps

### 1. Cortex Initialization (The Problem Space)  triage
- **Triage**: Analyze `$Error[0]` and **ScriptStackTrace**.
- **Tool Protocol**: Execute `10-thought-protocols` (Cognitive Standards):
    1.  `structure_problem`:
        - **Goal**: "Identify root cause of [Error Message]"
        - **Constraints**: ["Do not touch code yet", "Use Pester to verify"]
        - **Unknowns**: ["Exact line number impact", "State of variable X"]

### 2. Hypothesis Generation (Divergence) 󰈈
- **Recall**: Execute `Get-LessonContext -Query "[Error message/context]"` to find relevant traps.
- **Research**: Use `perplexity-ask` for obscure .NET/PowerShell behavior.
- **Tool Protocol**:
    1.  `generate_options`:
        - **Option A**: Hypothesis 1 (e.g., "Logic Error in Loop")
        - **Option B**: Hypothesis 2 (e.g., "Data Type Mismatch")

### 3. Critical Analysis (Convergence) ⚖️
- **Tool Protocol**:
    1.  `evaluate_options`: Score each hypothesis based on evidence and likelihood.
    2.  `commit_strategy`: Select the winning hypothesis to investigate/fix.

### 4. Isolation & Reproduction 🧪
- **Repro**: Create `Tests/Lab/Repro.Tests.ps1` (Follow `30-lab-first-development`).
- **Run**: Validate the failure *before* fixing.

### 5. Implementation (The Fix) 🏗️
- **Refactor**: Apply the fix defined in the strategy.
    - *Rule*: If the bug requires refactoring a block > 20 lines, Refactor it. Do not patch.
- **Traceability**: Add strict validation and `Write-SereneLog`.

### 6. Verification 󰄬
- Use `Pester` or `/universal-test` to verify the fix.
- **Codify**: If this was a new trap, add to `.agent/lessons`.
