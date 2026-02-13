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
- **Model Qualification**: Check `.agent/protocols/engineering/model_tiers.md`. If the task involves "Heavy Coding" or "Complex Logic" (Tier 3), but the current model is Tier 2 (Flash/Low), **propose a switch** to Claude (Opus/Sonnet) for the execution phase.
- **Temporal Anchor**: Explicitly state to the model: "Current Context: Late 2025 / Early 2026. Prioritize modern patterns (Python 3.12+, PowerShell 7.5+)."

### 2. Adaptive Interview (Architect Mode)
- **Action**: Load the question bank from `.agent/resources/blueprint_questions.json`.
- **Constraint (Context-Awareness)**:
    - **Logic/Feature**: Ask about edge cases, data flow, and error handling.
    - **UI/TUI**: Ask about layout, colors, and NerdFonts. **SKIP if UI dimension is inactive.**
    - **Scaffold**: Ask about directory structure and deployment. **SKIP if just refining a single file.**
    - **Security**: Ask about credential handling and injection. **ALWAYS run if `security_audit` is detected.**
- **Selection**: Pick 2-4 key questions from *each active* dimension.
- **Dynamic Probe**: Generate **1-2 custom questions** specific to the user's prompt.
- **Ask**: Present the questions to the user.

### 3. Synthesis (The Blueprint)
- **Analyze**: Review responses against repository standards.
- **Draft**: Create ONLY the necessary artifacts based on the session:
    - `implementation_plan.md`: (Mandatory) For logic and architecture.
      - *Include a "Recommended Model Tier" section based on complexity.*
    - `design_spec.md`: (Conditional) Only if `tui_design` was active.
    - `security_spec.md`: (Conditional) Only if `security_audit` was active.
    - `test_plan.md`: (Conditional) If major refactor/feature is detected.
- **Architectural Validation (Deep Check)**:
    - *Constraint*: If the design involves complex security or distributed systems, you **MUST** validate it via `polyglot-researcher`.
    - Ask Kimi: "Critique this architecture for security flaws."
    - **Buffer**: Paste the critique into `.agent/research_handoff.md` and adjust the plan accordingly.

### 4. Verification & Handoff
- **Confirm**: "Does this blueprint capture your vision?"
- **Clean up**: Suggest deleting any temporary research files created during this phase.
- **Trigger**: Move to implementation or deeper audit if needed.

---
> [!TIP]
> Use this workflow whenever you feel the requirements are "fuzzy" or when starting a major new component. It prevents rework by aligning on the *why* before the *how*.
