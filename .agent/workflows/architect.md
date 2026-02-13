---
description: Construct a detailed Implementation Plan and Phased Task List designed for model handoff (Opus/Flash).
---

# 🏗️ Workflow: Architect (Plan for Execution)

Use this workflow to **structure complex work** before asking another model to execute it. It automates the "Detailed Implementation Plan + Phased Task" pattern.

## Goals
1.  **Analyze** the user request and codebase depth.
2.  **Design** a robust `implementation_plan.md`.
3.  **Phase** the work in `task.md` for easy delegation.
4.  **Assign** the best model (Tier 1/2/3) for each phase.

## Steps

### 1. Deep Analysis (The Survey)
- **Codebase Search**: Use `grep_search`, `list_dir`, and `view_file` to map all relevant files.
- **Dependency Check**: Identify what modules/libraries are involved.
- **Complexity Assessment**: Determine if this needs a "Titanium" (Heavy Safety) or "Flash" (Speed) approach.

### 2. The Blueprint (`implementation_plan.md`)
- Create or Update `implementation_plan.md` with:
    - **Goal Description**: Clear, one-sentence objective.
    - **Proposed Changes**:
        - Group by Component (e.g., `Core Logic`, `UI`, `Tests`).
        - *Crucial*: Add specific "Implementation Hints" for the coding agent (e.g., "Use `subprocess.run` with text encoding", "Use `Write-SereneHost`").
    - **Verification Plan**:
        - Automated: Exact Pester commands.
        - Manual: Step-by-step human verification.

### 3. The Roadmap (`task.md`)
- Reset or Update `task.md` with a **Phased Approach**:
    - **Phase 1: Scaffolding/Setup** (Tier 2 - Flash/Gemini)
    - **Phase 2: Core Logic Deep Work** (Tier 3 - Claude Opus/Sonnet)
    - **Phase 3: UI & Polish** (Tier 2/3 - Gemini/Claude)
    - **Phase 4: Verification & Tests** (Tier 2 - Flash)
- **Format**:
    ```markdown
    - [ ] Phase 1: Setup <!-- id: 1 -->
        - [ ] Create directory structure (@GeminiFlash) <!-- id: 2 -->
    - [ ] Phase 2: Core Logic <!-- id: 3 -->
        - [ ] Implement complex algorithm (@ClaudeOpus) <!-- id: 4 -->
    ```

### 4. Handoff Packet
- **Notify User**: "Blueprint ready. Recommended Handoff:"
    - "Phase 1 -> Gemini Flash (Speed)"
    - "Phase 2 -> Claude Opus (Logic)"
- **Action**: Ask user to review the plan before starting execution.

## 🚀 Usage Guide (User Workflow)
1. **Trigger**: Switch to **Gemini 3 Pro (High)** (me) and run `/architect [Your Task]`.
2. **Review**: Check the generate `implementation_plan.md` and `task.md`.
3. **Execute**:
    - Look at the tag (e.g., `Phase 1 (@GeminiFlash)`).
    - Switch to that model.
    - Say: **"Execute Phase 1"**.
4. **Repeat**: When Phase 1 is done, switch to the next model for Phase 2.
