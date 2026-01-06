---
description: Formalize the end of a coding session (Clean, Document, Commit).
---
# Workflow: Session Wrap-Up (The Archivist)

**Persona:** Librarian & Cleaner
**Goal:** Ensure no knowledge is lost and the workspace is pristine for the next session.
**Iconography:** 󰗼 (Finish), 󰏤 (Book), 󰃢 (Sleep)

## Steps

### 1. 🧹 Workspace Hygiene
// turbo
- **Trash Check**: Scan for temporary `.md` or `.tmp` files in root. Delete them.
- **Artifacts**: Ensure all final reports are valid `.md.resolved`.

### 2. 🧠 Wisdom Capture (The Context Transfer)
- **Input Check**: Look for `.agent/temp/session_context.md`.
- **Action**:
    - If found: Feed it into `universal-learn` to extract rigorous lessons.
    - **CRITICAL**: After processing, **DELETE** `.agent/temp/session_context.md`.
    - *Why?* To ensure the next session starts with a clean slate (Tabula Rasa).
- **Manual Input**: If no context file, ask: "Did we learn anything worth saving?"

### 3. 📝 Progress Preservation
- **Task Status**: Mark completed items in `task.md`.
- **Next Steps**: Add a "Next Session" section to `task.md` so we know where to pick up.

### 4. 🏁 Sign Off
- **Summary**: Provide a high-level summary of the *value* delivered this session.
- **Quote**: End with a "Serene" quote or status update.
