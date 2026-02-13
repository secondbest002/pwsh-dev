---
description: High-level architectural guidance to prevent technology mismatches and repeat mistakes.
---
# Workflow: Universal Mentor (The Sensei) 🎍

**Goal:** Provide architectural guidance and technology validation before implementation begins, ensuring the user avoids known pitfalls.
**Iconography:** 🎍 (Sensei), 🎯 (Validation), ⚖️ (Trade-offs)

## Steps

### 1. Mode Selection (The Sensei's Hat)
- **Action**: Ask the user what kind of guidance they need:
    - **Architect**: High-level design, patterns, and trade-offs.
    - **Auditor**: Security, safety, and protocol compliance.
    - **Optimizer**: Performance, speed, and technical debt reduction.

### 2. Adaptive Scrutiny
- **Mode: Architect**:
    - **Insight**: Search `.agent/lessons/` for related architectural patterns.
    - **Challenge**: Load heuristics from `mentor_principles.json`. Challenge the tech stack choice.
- **Mode: Auditor**:
    - **Scan**: Run `PSScriptAnalyzer` or `Ruff` on the target code.
    - **Verify**: Check against Protocol 11 (Hybrid Core) and Protocol 10 (Standards).
- **Mode: Optimizer**:
    - **Identify**: Look for "Code Smells" (Monolithic files, hardcoded paths).
    - **Benchmark**: Suggest performance targets and simplification strategies.

### 3. Trade-off Matrix (The Balance)
- **Logic**: Compare approaches based on the selected mode:
    - *Architect*: Speed vs Maintainability.
    - *Auditor*: Safety vs Convenience.
    - *Optimizer*: Current State vs Ideal State.
- **Draft**: Create a `mentor_guidance.md` artifact.

### 4. The Sensei's Verdict
- **Action**: Provide a clear recommendation based on the selected mode.
- **Handoff**: Suggest moving to `/universal-blueprint` for implementation planning.

---
> [!IMPORTANT]
> Use this workflow *at the very beginning* of a project or when debating a major change in direction. It is the "Sanity Check" before the "Blueprint".
