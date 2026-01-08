---
description: Capture the full context of the current session for transfer or learning.
---
# Workflow: Context Transfer (The Brain Dump) 📥

**Goal:** Dump the current mental state (Objectives, Decisions, Traps) into a temporary buffer.
**Iconography:** 📥 (Dump), 🧠 (Context), 💾 (Save)

## Trigger
Run this when you are about to `wrap-up` or when the session is getting too long and you need to "Save Game".

## Steps

### 1. The Context Dump
- **Analyze**: Look at the entire conversation history and `task.md`.
- **structure**:
    - **Session Goal**: What were we trying to do?
    - **Achievements**: What actually worked?
    - **Traps/Blockers**: What failed? (Crucial for `universal-learn`)
    - **Decisions**: Why did we choose Architecture A over B?
    - **Open Loops**: What is left unfinished?

### 2. File Persistence
- **Action**: Write the analysis to `.agent/temp/session_context.md`.
- **Note**: If the file exists, APPEND to it (Concept of "Running Notes").

### 2.5. Dual-Purpose Checkpoint (Flight Log)
- **Action**: Also create a compressed checkpoint in `.agent/memories/session_logs/`.
- **Format**: Same as `/wrap-up` checkpoint (S__ block with @focus, @status, @decided, @pending).
- **Why**: Serves both emergency recovery (parachute) and session continuity (flight log).

### 3. Handoff
- **Notify**: "Context Saved. Full dump → `.agent/temp/session_context.md`. Checkpoint → `.agent/memories/session_logs/`. Ready for `wrap-up` or `universal-learn`."

---
> "Preserve the thought, not just the code."
