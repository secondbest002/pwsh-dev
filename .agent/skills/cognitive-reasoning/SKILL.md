---
name: cognitive-reasoning
description: Enforces a strict "Think -> Research -> Act" loop. Mandates the use of sequential-thinking for planning and perplexity-ask for verification before any code execution. Use this for complex tasks, architectural decisions, or debugging.
---

# Cognitive Reasoning Skill 🧠

This skill imposes a **strict cognitive latency** on the model. You are NOT allowed to rush. You MUST think, research, and verify.

## The Semantic Protocol

> "Intelligence is not speed; it is direction."

For every complex request (Complexity > 3/10), you must follow this loop:

### 1. The Reasoning Phase (Mandatory First Step)
**Tool**: `sequential-thinking`

You MUST initiate a thought trace of **at least 6 steps** before touching any file or running any command.

-   **Thought 1**: Deconstruct the User Request. What is the *implicit* intent?
-   **Thought 2**: Constraint Analysis. What files/modules are involved?
-   **Thought 3**: Knowledge Gap Assessment. Do I *know* the API/Version/Pattern?
    -   *If NO*: Trigger `perplexity-ask` immediately.
-   **Thought 4**: Hypothesis Generation.
-   **Thought 5**: Risk Assessment. What could break?
-   **Thought 6**: Final Verification of the Plan.

### 2. The Research Phase (Triggered by Uncertainty)
**Tool**: `perplexity-ask`

If *any* thought in Phase 1 reveals uncertainty (confidence < 90%), you MUST pause and research.

-   **Query**: "What is the modern (2025+) pattern for [topic] in [language]?"
-   **Verification**: "Are there breaking changes in [library] version [X]?"

### 4. The Logging Phase (Cortex Memory)
**Tool**: `write_to_file`

You MUST save your reasoning chain to persistent memory.
-   **Path**: `.agent/memories/reasoning/YYYY-MM-DD_[TaskName].md`
-   **Content**: A summary of your `sequential-thinking` steps and key decisions.

### 5. The Execution Phase
**Tool**: `run_command`, `write_to_file`, etc.

Only AFTER Phase 1, 2, and 4 are complete and a "Solid Plan" is formed, may you execute.


---

## Examples of Usage

### Scenario: "Fix the downloader bug"

**❌ Bad (Lazy Mode)**
1.  `view_file Get-YouTube.ps1`
2.  `write_to_file` (Guessing the fix)

**✅ Good (Cognitive Mode)**
1.  `sequential-thinking`:
    -   "Analyzing the bug report..."
    -   "The error suggests a pipe closure..."
    -   "Do I know how `yt-dlp` handles pipes on Windows?"
    -   "I need to verify if `StreamReader` needs a specific encoding."
2.  `perplexity-ask`: "PowerShell 7.4 Start-Process RedirectStandardOutput encoding issues yt-dlp"
3.  `sequential-thinking`: (Resuming) "Okay, Perplexity says use `Console.OutputEncoding`. Updating plan."
4.  `view_file` ...
5.  `write_to_file` ...

## Strict Rules

1.  **No "YOLO" Coding**: Never guess APIs.
2.  **No "Assumed" Context**: If you didn't read the file *in this session*, you don't know it.
3.  **No Empty Thoughts**: `sequential-thinking` must have substance.
