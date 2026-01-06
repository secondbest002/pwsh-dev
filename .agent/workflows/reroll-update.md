---
description: Undo recent changes and restore previous stable state
---
# Workflow: Reroll Update (The Time Traveler)

**Persona:** Safety Specialist
**Goal:** Restore the module to a known good state after a failed update or optimization.
**Iconography:** 󰚒 (Roll), 󰅚 (Fail), 󰄬 (Safe)

## Steps

### 1. State Analysis
// turbo
- **Git Check**: Run `git status` and `git diff`.
- **Manual Check**: List files modified in the last 60 minutes.

### 2. Restoration Strategy

#### Option A: Rollback to Last Checkpoint (Recommended)
// turbo
- List available checkpoints:
    ```powershell
    git tag -l "checkpoint-*" --sort=-creatordate | Select-Object -First 5
    ```
- User picks one → `git reset --hard checkpoint-xxx`

#### Option B: Rollback to Specific Commit
// turbo
- Show recent history: `git log --oneline -10`
- User picks commit → `git reset --hard <commit-hash>`

#### Option C: Undo Specific Files Only
// turbo
- Keep other changes, restore specific file:
    ```powershell
    git checkout HEAD -- path/to/file.ps1
    ```

#### Safety Notes
- Do NOT delete new tests/docs unless explicitly told.
- Always verify module loads after rollback.

### 3. Restoration (Turbo)
// turbo-all
- `git checkout .` OR replace content from agent history.
- Run `Import-Module . -Force` to confirm stability.

### 4. Verification
- Run `test-module` suite.
- Re-run `audit-module` to ensure the scorecard is at least as good as before.

### 5. Post-Mortem
- Use `Invoke-EXVS -Mode panel` to summarize why the rollback was needed and how to avoid it next time.
