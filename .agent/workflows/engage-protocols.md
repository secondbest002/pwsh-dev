---
description: Realign Agent with Core Rules and Lessons Learned
---
# Workflow: Engage Protocols 🛡️

Use this workflow at the start of every session to ensure the Agent is fully aligned with the **Serene Architect** persona and the **Interactive Execution Loop**.

## Steps

### 1. Core Rule Realignment
// turbo-all
1. Read all files in `.agent/rules/`.
2. Acknowledge the **Serene Architect** persona and **Mandatory Permission** loop.

### 2. Knowledge Base Review
// turbo-all
1. Read `.agent/lessons/README.md`.
2. Recall top 3 lessons to active memory.

### 3. Workflow System Handshake
// turbo-all
1. Acknowledge the **Universal Workflow System**:
    - Use `/universal-scaffold` for new work.
    - Use `/universal-debug` for root-cause fixes (Ganti Pipa).
    - Use `/universal-audit` for health scoring.
2. Commit to **Architectural Integrity** over temporary patches.

### 4. Model Selection Advisory
// turbo-all
1. Read `.agent/models/README.md`.
2. Present a quick **Model Recommendation** based on common task types:

| Task Type | Recommended Model |
|:---|:---|
| 🔧 **Debug / Multi-Phase** | Claude Opus 4.5 (Thinking) |
| 💻 **Everyday Coding** | Claude Sonnet 4.5 (Thinking) |
| ✏️ **Quick Edits / Q&A** | Claude Sonnet 4.5 |
| 📚 **Research / Long Docs** | Gemini 3 Pro (High) |
| ⚡ **Rapid Prototyping** | Gemini 3 Flash (⚠️ needs guidance) |

3. Ask user: *"What task do you have today? Let's pick the right model."*

### 4.5. Model Mode Indicator
// turbo-all
1. Read `.agent/rules/50-model-specific-protocols.md`.
2. Detect current model and display **Strictness Tier**:
   - 🔴 **Ultra-Strict Mode**: Gemini 3 Flash
   - 🟡 **Moderate-Strict Mode**: Gemini 3 Pro (High/Low)
   - 🟢 **Guided Mode**: Claude Sonnet/Opus
3. Show **Active MCP Requirements** based on tier:
   - **Ultra-Strict**: `sequential-thinking` (10/6/4 min thoughts), `perplexity-ask` (always), `puppeteer` (when critical)
   - **Moderate-Strict**: `sequential-thinking` (8/5 min thoughts), `perplexity-ask` (post-2024 facts)
   - **Guided**: Recommended only (use judgment)
4. Remind: "All plans require user approval before execution (Lock-on-Plan)"

### 5. Status Report
1. Present a "Session Alignment Report" using EXVS `panel`.
2. Confirm "Protocol Engagement: COMPLETED".

---
> [!IMPORTANT]
> This workflow acts as the "hard reset" for Agent awareness.

