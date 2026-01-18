# Workflow: The Briefing Room 🤝

**Role**: Collaboration Protocol between IDE Agent and Gemini CLI.

## The Concept
We do not use complex "bridge" modules. We use a **Shared Briefing File**.
- **The Agent (Architect)**: Prepares the Briefing.
- **The User (Executive)**: Orders the Audit.
- **The Gemini CLI (Auditor)**: Critiques the work.

## Steps

### 1. Preparation (Agent)
The Agent creates or updates `.agent/BRIEFING.md`.
- Fills in **Objective**, **Context**, and **Code Candidate**.
- Asks specific questions.

### 2. The Handoff (User)
The User switches to the terminal running `gemini` and runs:
```bash
gemini audit .agent/BRIEFING.md
```
*(Or manually passes the file content if using a lighter setup)*

### 3. The Audit (Gemini)
Gemini analyzes the briefing and outputs a **Critique** in the terminal.

### 4. The Loop (Agent)
The User signals the Agent to read the feedback:
- "Read the terminal output" inside the session.
- Agent uses `read_terminal` or `read_clipboard` to ingest the critique.
- Agent refines the code based on the critique.

## Rules of Engagement
- **No Hallucinations**: Agent must never assume the audit passed without seeing the output.
- **Explicit Handoff**: Agent must explicitly say "I have prepared the briefing, please run..."

## 🎓 The Gemini Intern Modes

We extend the briefing concept to offload specific tasks:

### 📜 The Scribe (Docs)
- **File**: `.agent/BRIEFING_DOCS.md`
- **Command**: `audit .agent/BRIEFING_DOCS.md`
- **Goal**: Generate formatted documentation so the Agent doesn't have to context-switch.

### 🧪 The QA Engineer (Tests)
- **File**: `.agent/BRIEFING_TESTS.md`
- **Command**: `audit .agent/BRIEFING_TESTS.md`
- **Goal**: Scaffold boilerplate Pester 5 tests to ensure coverage.
