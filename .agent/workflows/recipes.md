---
description: Strategic combinations of workflows (Discovery -> Blueprint -> Architect) for deep planning, debugging, and learning.
---

# 🍳 Workflow: Recipes (Strategic Combos)

Use this workflow to **chain multiple workflows** together for comprehensive results.

## 🥘 Select a Recipe

### 1. The "Deep Feature" (For New/Complex Features)
> **Goal**: Ensure a new feature is well-researched, aligned with requirements, and ready for execution.

**Sequence**:
1.  **Run `/discovery`**:
    -   *Why*: Validate feasibility, check user skills, find existing patterns.
    -   *Output*: Feasibility Report.
2.  **Run `/universal-blueprint`**:
    -   *Why*: Gather "fuzzy" requirements (TUI, Security, Standards).
    -   *Output*: High-level Design & Requirements.
3.  **Run `/consult` (Optional)**:
    -   *Why*: Discuss specific trade-offs or design choices found in the Blueprint.
    -   *Output*: Consensus on approach.
4.  **Run `/architect`**:
    -   *Why*: Create the `implementation_plan.md` and Phased `task.md`.
    -   *Output*: Ready-to-execute Packet.

---

### 2. The "Quick Fix" (For Bugs)
> **Goal**: Rapidly diagnose and plan a fix without over-engineering.

**Sequence**:
1.  **Run `/universal-debug` (or systematic-debugging skill)**:
    -   *Why*: Find the root cause (not just the symptom).
    -   *Output*: Root Cause Analysis.
2.  **Run `/architect`**:
    -   *Why*: If the fix involves >1 file or complex logic, plan it.
    -   *Output*: Phased Task (e.g., Phase 1: Test Repro, Phase 2: Fix).

---

### 3. The "Scholar" (For Learning)
> **Goal**: Understand a concept deepy and document it.

**Sequence**:
1.  **Run `/consult`**:
    -   *Why*: Ask questions and get high-level explanations.
2.  **Run `/universal-learn`**:
    -   *Why*: Crystalize that knowledge into a permanent Lesson or Rule.
    -   *Why*: Crystalize that knowledge into a permanent Lesson or Rule.

---

### 4. The "Iron Dome" (Security Hardening)
> **Goal**: Proactively secure a component using Titanium-grade standards.

**Sequence**:
1.  **Run `/threat-modeling` (Skill)**:
    -   *Why*: Identify STRIDE threats before writing code.
    -   *Output*: Threat Model & Risk Assessment.
2.  **Run `/discovery`**:
    -   *Why*: Research specific mitigations (e.g., "How to sanitize XML in PowerShell").
    -   *Output*: mitigation strategies.
3.  **Run `/architect`**:
    -   *Why*: Plan the security controls implementation.
    -   *Output*: Phased Implementation Plan (Safety First).

---

### 5. The "Phoenix" (Refactoring/Rebuild)
> **Goal**: Modernize legacy code or pay down technical debt.

**Sequence**:
1.  **Run `/kaizen` (Skill) or `/universal-audit`**:
    -   *Why*: Analyze the current state and identify anti-patterns.
    -   *Output*: Audit Report & Refactoring Strategy.
2.  **Run `/architect`**:
    -   *Why*: Create a safe, phased migration plan (e.g., "Scaffold Python -> Port Logic -> Deprecate PowerShell").
    -   *Output*: Migration Plan.

---

### 6. The "Scribe" (Documentation)
> **Goal**: Create comprehensive, user-friendly documentation.

**Sequence**:
1.  **Run `/consult`**:
    -   *Why*: Explain the feature/module to me (Gemini) to ensure I understand it fully.
    -   *Output*: A clear mental model of the subject.
2.  **Run `/doc-coauthoring` (Skill)**:
    -   *Why*: Generates structured docs (Tutorials, References, Explanations).
    -   *Output*: `.md` files in `Docs/` or `.agent/lessons/`.

---

### 7. The "Speed Run" (Quick Answers)
> **Goal**: Get immediate answers or quick script fixes.

**Sequence**:
1.  **Run `/fast`**:
    -   *Why*: Disables overhead and cognitive checks.
2.  **Run `/consult`**:
    -   *Why*: Ask the question.
    -   *Output*: Immediate answer, code snippet, or one-liner.

---

### 8. The "Deep Dive" (Complex Logic)
> **Goal**: Solve a difficult engineering problem with full reasoning.

**Sequence**:
1.  **Run `/deep`**:
    -   *Why*: Enforces sequential thinking and verification.
2.  **Run `/architect`**:
    -   *Why*: Plan the solution carefully.
    -   *Output*: Robust Implementation Plan.
