---
description: Formalize the end of a coding session (Clean, Document, Commit).
---
# Workflow: Session Wrap-Up (The Archivist)

**Persona:** Librarian & Cleaner
**Goal:** Ensure no knowledge is lost and the workspace is pristine for the next session.
**Iconography:** 󰗼 (Finish), 󰏤 (Book), 󰃢 (Sleep)

## Steps

### 0. 📊 Session Summary (Project SOUL)
// turbo-all
1. **If SDK available**: Generate comprehensive session summary:
   ```powershell
   Import-Module EmptyX.AgentSDK -Force
   $summary = Get-SessionSummary
   # Display: Session ID, Duration, MCP Usage, Quality Status
   ```
2. Display session metrics:
   - Duration (minutes)
   - MCP calls breakdown
   - Tasks completed
   - Quality gate status (PASS/PARTIAL/FAIL)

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

### 2.5. 📝 Session Checkpointing (Flight Log)
// turbo
1. **Update Scratchpad**: Call `Update-EXSessionFocus -Focus [Current Task]` and `Set-EXMemory` for any module-specific successes.
2. **Generate Session Log Filename**: `YYYY-MM-DD-session-XX.md` (increment XX based on existing logs for today).
3. **Create Checkpoint Block**:
   ```markdown
   ## Session Checkpoint
   
   [[ S__ |
   @focus: [Current Task/Project]
   @status: [Active/Paused/Completed]
   
   @decided: [Key Decision A], [Key Decision B]
   @pending: [Next Step X], [Next Step Y]
   
   !checkpoint ]]
   ```
3. **Save to**: `.agent/memories/session_logs/[filename]`.
4. **Include**: Brief summary of work done, key decisions, and next steps.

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

### 4. 🏁 Sign Off (with SDK Finalization)
1. **If SDK available**: End the session:
   ```powershell
   $final = Stop-AgentSession
   # Session finalized with ended_at timestamp
   ```
2. **Summary**: Provide a high-level summary of the *value* delivered this session.
3. **Quote**: End with a "Serene" quote or status update.

---

> [!TIP]
> Session data is preserved in `.agent/state/sessions/` for historical analysis.
> Use `Get-SessionStats` anytime to check current session metrics.
