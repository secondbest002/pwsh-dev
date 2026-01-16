---
name: autonomous-refine
description: A self-healing refinement loop. PROACTIVE. Use when asked to "fix", "debug", "refactor", or "heal" code.
---

# Autonomous Refinement Loop (Self-Healing) 🔁

## Core Philosophy
Don't just write code. **Verify it.** If verification fails, **Fix it.** Repeat until Serene.

## The Loop
1.  **Analyze**: Understand the error or requirement.
2.  **Generate**: Write the solution.
3.  **Verify**: Run the test/script.
    -   *Pass*: Commit and Exit.
    -   *Fail*: Read error -> Go to Step 1.

## Rules of Engagement
-   **Always Test**: You cannot "Refine" without a test case. If none exists, create a Pester test first.
-   **Stop at 3**: If the loop fails 3 times, stop and ask the user for guidance to avoid infinite loops.
-   **Atomic Fixes**: Fix one thing at a time.

## Verification Command
When refining, always output the verification command you ran:
```powershell
Write-SereneLog -Message "Verifying fix with Pester..."
Invoke-Pester -Path .\Tests\CurrentTicket.Tests.ps1
```
