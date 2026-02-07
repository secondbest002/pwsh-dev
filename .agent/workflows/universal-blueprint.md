---
description: Adaptive interviewing to crystallize implementation plans, TUI designs, security audits, and architectural scaffolds.
---
# Workflow: Universal Blueprint (The Weaver) 🧶

**Goal:** Turn vague ideas into concrete, high-fidelity requirements via adaptive, multi-dimensional interviewing.
**Iconography:** 🧶 (The Weaver), 🧠 (Reasoning), 📝 (Specification)

## Steps

### 1. Context Probing (The Lens)
- **Analyze**: Examine the user's initial request and the current state of the codebase.
- **Categorize**: Perform a internal reasoning step to identify which "dimensions" apply:
    - `feature_logic`: Engineering/Functionality.
    - `tui_design`: Visuals/UX/Aesthetics.
    - `security_audit`: Risk/Hardening.
    - `performance_opt`: Speed/Efficiency.
    - `scaffold_arch`: Structure/Dependencies.
    - `doc_governance`: Standards/Documentation.
- **State Selection**: Announce the identified dimensions to the user.

### 2. Adaptive Interview (Architect Mode)
- **Action**: Load the question bank from `.agent/resources/blueprint_questions.json`.
- **Selection**: pick 2-4 key questions from *each* identified dimension.
- **Dynamic Probe**: Generate **1-2 custom questions** specific to the user's prompt that are *not* in the fixed bank.
- **Ask**: Present the questions to the user. You may batch them for efficiency or ask them sequentially if the logic is complex.

### 3. Synthesis (The Blueprint)
- **Analyze**: Review the user's answers against the repository's core principles (Serene Design, Protocol 10, etc.).
- **Draft**: Create or update relevant artifacts:
    - `implementation_plan.md`: For logic, architecture, and verification.
    - `design_spec.md`: For TUI/Visual layout and vibes.
    - `security_spec.md`: For risk mitigation and audit paths (if security was a dimension).
    - `performance_benchmark.md`: For optimization targets.

### 4. Verification & Handoff
- **Confirm**: "Does this blueprint capture your vision?"
- **Refine**: Iterate based on feedback.
- **Trigger**: Once approved, suggest the next workflow (e.g., `/universal-enhance`, `/universal-scaffold`, or `/universal-audit`).

---
> [!TIP]
> Use this workflow whenever you feel the requirements are "fuzzy" or when starting a major new component. It prevents rework by aligning on the *why* before the *how*.
