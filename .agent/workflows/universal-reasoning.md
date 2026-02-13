---
description: Activates the Strict Cognitive Mode for deep reasoning and complex problem solving.
---

# Workflow: Universal Reasoning (The Thinker) 🧠

**Goal**: Solve complex problems by enforcing deep thought and external research.
**Iconography**: 🧠 (Think), 🔎 (Research), 🛡️ (Safe)

## Steps

### 1. Protocol Engagement
-   **Read Skill**: `view_file .agent/skills/cognitive-reasoning/SKILL.md` (Auto-loaded).
-   **Read Protocol**: `view_file .agent/protocols/governance/05-cognitive-standards.md`.
-   **Acknowledge**: "Strict Cognitive Mode Engaged. I will think before I act."

### 2. Context & Definition
-   **Input Analysis**: dissect the user's request.
-   **Context Probe**: Run `.agent/scripts/Get-ContextProbe.ps1 -Query "[Keywords]"` to find relevant files.
-   **Scope Definition**: What is in vs. out of scope?

### 3. The Reasoning Loop (Sequential Thinking)
// turbo
-   **Execute**: `sequential-thinking` (Min 6 steps).
    -   Deconstruct.
    -   Hypothesize.
    -   Gap Analysis.

### 4. The Research Loop (Perplexity)
**Condition**: *If confident < 90% or dealing with new APIs.*
-   **Execute**: `perplexity-ask`.
    -   Query: Modern patterns, recent breaking changes, security best practices.

### 5. Cortex Memory (Logging)
-   **Save**: Write thought summary to `.agent/memories/reasoning/`.

### 6. Implementation Planning
-   Create `implementation_plan.md` based *only* on the verified thoughts.

### 7. The Tribunal (Peer Review)
-   **Execute**: `Submit-PlanToJudge -Path implementation_plan.md` (via GeminiBridge).
-   **Outcome**: If REJECTED, return to Step 3.

### 8. Execution
-   Proceed with coding, strictly following the approved plan.
