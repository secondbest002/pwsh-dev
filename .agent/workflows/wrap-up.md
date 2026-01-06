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

### 3.5. 🔄 Source Control Sync (The Git Handshake)

#### Pre-Flight Safety (Create Checkpoint)
// turbo
- **Checkpoint Tag**: Create a "save point" before any push:
    ```powershell
    $tag = "checkpoint-$(Get-Date -Format 'yyyyMMdd-HHmm')"
    git tag $tag
    ```
- **Why**: This is our rollback anchor — we can always return here via `/reroll-update`.

#### Stage & Review
// turbo
- Stage all changes: `git add .`
- Show status: `git status`
- **Ask User**: "Ready to commit & push these changes?"

#### If Approved
// turbo
- Commit: `git commit -m "[Session] <brief summary>"`
- Push tags first: `git push --tags`
- Push commits: `git push`

#### If Declined
- Skip push, remind: "Don't forget to commit manually later!"

### 4. 🏁 Sign Off
- **Summary**: Provide a high-level summary of the *value* delivered this session.
- **Quote**: End with a "Serene" quote or status update.
