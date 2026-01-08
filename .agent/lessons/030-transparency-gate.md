# Lesson 030: The Transparency Gate (Git Hygiene) 🛡️

## The Trap
**Refactor Shock**: When an Agent performs a major structural cleanup (e.g., moving rules to an archive, deleting legacy configs), the VS Code Source Control panel lights up with dozens of changes. If the Agent simply says "Task Complete" without explaining why there are 50+ deletions (D) or new files (U), the user may panic, suspecting destructive data loss or a hallucination.

## The Solution
**The Transparency Gate**: When moving or deleting files, proactively explain the Git lifecycle markers to the user.

- **D (Deleted)**: "I moved these files to [Location], so Git sees them as deleted from the old path."
- **U (Untracked)**: "These are the new folders/files I created."
- **M (Modified)**: "I updated these existing core files."

Connect the visual state of the IDE to the technical actions taken.

## The Why
Collaborative coding is 30% Logic and 70% Trust. By demystifying the "Red and Green" markers in Source Control, you reduce the user's cognitive burden and prevent unnecessary interruptions for clarification.

---
> [!IMPORTANT]
> A clean `/wrap-up` is the only way to resolve Refactor Shock. Don't leave the user in a "Dirty" Git state without explaining the path to a "Clean" Commit.
