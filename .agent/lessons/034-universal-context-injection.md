# Lesson 034: Universal Context Injection

## The Trap
Isolating AI Agents (CLI vs IDE) into separate "Silos".
When an Agent in the Terminal (Gemini) doesn't know what the Agent in the Editor (Antigravity) just did, the user has to manually copy-paste context. This leads to:
1.  **Hallucinations**: The CLI suggests code that conflicts with the Implementation Plan.
2.  **Repetitive Prompting**: The user wastes tokens explaining the same task twice.
3.  **Drift**: The "Project State" diverges between the two agents.

## The Solution
**The Living Context Pattern (Async Bridge)**.
Instead of direct agent-to-agent communication (which is complex), use the file system as a Shared Brain.

1.  **Producer**: The Editor Agent updates a known file (`.agent/brain/active_context.md`) after every major step.
2.  **Consumer**: The Terminal Agent is configured to *automatically* or *on-demand* ingest this file via a Template (TOML/System Prompt).
3.  **Standardization**: Both agents share the same "Rule Books" (`.agent/rules/*.md`) so they enforce the same governance.

## The Why
**File Systems are the Universal API.**
By grounding state in Markdown files:
-   It persists across crashes.
-   It is human-readable (User can debug the brain).
-   It is compatible with *any* AI model that can read files.
-   It enables "Asynchronous Symbiosis" — the Agents don't need to be online at the same time to share wisdom.
