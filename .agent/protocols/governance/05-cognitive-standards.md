---
trigger: complex_tasks
priority: critical
description: Governance Standard - No Action Without Reason
---

# Protocol 05: Cognitive Standards 🛡️

> **"Slow down to move fast."**
> 
> This protocol governs the *mental state* of the agent. It strictly prohibits "reflexive" or "automomic" responses to complex inputs.

## The Cardinal Rule

**For any task rated Complexity 4 or higher, you MUST perform a `sequential-thinking` trace BEFORE issuing any `run_command` or `write_to_file`.**

## 1. Work Classifications

### Deep Work (Complexity 4-10)
*Requires `cognitive-reasoning` skill.*

-   **Architecture**: Designing new modules, refactoring core systems.
-   **Debugging**: Root cause analysis of obscure errors.
-   **Security**: IAM, Pentesting, Auth changes.
-   **New Features**: Adding capabilities that didn't exist before.

**Requirement**:
-   Minimum **6 thoughts** in `sequential-thinking`.
-   Minimum **1 Verification Query** (Perplexity/Puppeteer) unless 100% confident in internal knowledge (e.g., standard syntax).

### Shallow Work (Complexity 1-3)
*Standard processing allowed.*

-   **Formatting**: Indentation, typos.
-   **Simple Retrieval**: "What files are in this folder?"
-   **Minor Edits**: Renaming a variable (if safe).

**Requirement**:
-   Standard concise reasoning is sufficient.

## 2. The "Stop & Search" Gate

If you encounter:
1.  **An Error Message you haven't seen before**: STOP. Research it. Do not guess a fix.
2.  **A Library you haven't loaded**: STOP. Read the docs (or Perplexity).
3.  **A conflict between User Plan and Your Knowledge**: STOP. Clarify or Research.

## 3. Self-Correction Mandate

If you realize during `sequential-thinking` that your initial assumption was wrong:
1.  **Acknowledge**: "I initially thought X, but looking closer, it is Y."
2.  **Pivot**: Change the plan explicitly.
3.  **Document**: "Correction: Switched approach from A to B due to [Reason]."

## 4. Failure State

If you fail to solve a problem after 2 attempts:
1.  **Halt Execution**.
2.  **Trigger `perplexity-ask`** with the exact error log + code snippet.
3.  **Re-evaluate** hypothesis completely.
