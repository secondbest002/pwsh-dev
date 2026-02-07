---
description: High-level architectural guidance to prevent technology mismatches and repeat mistakes.
---
# Workflow: Universal Mentor (The Sensei) 🎍

**Goal:** Provide architectural guidance and technology validation before implementation begins, ensuring the user avoids known pitfalls.
**Iconography:** 🎍 (Sensei), 🎯 (Validation), ⚖️ (Trade-offs)

## Steps

### 1. Wisdom Mirror (Looking Back)
- **Scan**: Search `.agent/lessons/` for any files related to the user's current topic (e.g., "Python", "PowerShell", "Downloader", "TUI").
- **Recall**: Identify specific "Traps" we've fallen into before.
- **State**: Present the relevant lessons to the user as "Historical Context".

### 2. Concept Scrutiny (The Challenge)
- **Action**: Load heuristics from `.agent/resources/mentor_principles.json`.
- **Logic**: Challenge the user's initial tech stack or approach:
    - "You chose [Tech X]. Have we considered if [Tech Y] is better for the heavy lifting?"
    - "How does this fit with our previous decision to use Python-based cores for data scraping?"
- **Listen**: Wait for the user to defend or refine their choice.

### 3. Trade-off Matrix (The Balance)
- **Analyze**: Contrast two or three possible paths.
- **Dimensions**:
    - **Development Speed** vs **Runtime Performance**.
    - **Aesthetics** vs **Maintainability**.
    - **Integration Complexity** vs **Portability**.
- **Draft**: Create a `mentor_guidance.md` artifact showing the comparison.

### 4. The Sensei's Verdict
- **Logic**: Apply Protocol 10 and Serene Design principles.
- **Action**: Provide a clear recommendation.
- **Handoff**: Suggest moving to `/universal-blueprint` to detail the requirements once the "Mentor" phase is cleared.

---
> [!IMPORTANT]
> Use this workflow *at the very beginning* of a project or when debating a major change in direction. It is the "Sanity Check" before the "Blueprint".
