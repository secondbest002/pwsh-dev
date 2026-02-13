---
description: Standardized Mixed Model Strategy for Agentic Workflows
---
# Protocol: Mixed Model Strategy 🧠

This protocol defines the tiered usage of AI models to optimize for cost, speed, and capability.
The session typically initializes with **Tier 1** for planning and guidance.

## Model Tiers

### 🟢 Tier 1: Planning & Guidance
**Models**: Gemini 3 Pro (High)
**Usage**:
- **Session Initialization**: Always start here.
- **Planning**: Creating `implementation_plan.md`, analyzing requirements, `universal-blueprint`.
- **Guidance**: Answering high-level questions, brainstorming, architectural decisions.
- **Chatting**: General related conversation.

### 🟡 Tier 2: Lightweight Tasks
**Models**: Gemini 3 Pro (Low), Gemini 3 Flash
**Usage**:
- **Light Coding**: Simple scripts, one-off functions, minor bug fixes.
- **Repetitive Tasks**: Bulk updates, formatting, linting fixes.
- **Documentation**: Updating `README.md`, writing comments, simple docstrings.
- **Speed**: When low latency is prioritized over complex reasoning.

### 🔴 Tier 3: Heavyweight Engineering
**Models**: Claude Opus 4.5 Thinking, Claude Sonnet 4.5 Thinking, Claude Sonnet 4.5
**Usage**:
- **Complex Logic**: Core algorithm implementation, race condition debugging.
- **System Architecture**: Designing module interactions, refactoring core systems.
- **Security**: Auditing, penetration testing logic, input validation.
- **Heavy Coding**: Writing entire modules, complex classes, or asynchronous systems.

## Workflow Integration

- **Switching**: The user or agent should switch models when the task nature changes (e.g., moving from Planning [Tier 1] to Complex Implementation [Tier 3]).
- **Blueprinting**: During `universal-blueprint`, identify if the upcoming work requires Tier 3 reasoning and advise accordingly.
