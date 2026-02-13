# 🧠 Model Selection Router

This document defines the strategic roles for each AI model to maximize efficiency and quality.

## 🎯 Primary Roles

| Role | Model | Reason |
| :--- | :--- | :--- |
| **PLANNING & STRATEGY** | **Gemini 3 Pro (High)** | Massive 1M+ context window allows it to ingest all project docs, history, and requirements to form comprehensive plans. |
| **HEAVY CODING & LOGIC** | **Claude 3.5 Sonnet / Opus 4.5** | Superior reasoning, debugging, and instruction following. Best for complex implementation and refactoring. |
| **LIGHT CODING & TASKS** | **Gemini 3 Flash / Pro (Low)** | Extremely fast and low cost. Ideal for simple scripts, quick fixes, and basic data transformation. |

## workflows

### 1. The "Architect" Workflow (Planning Phase)
**Model:** Gemini 3 Pro (High)
**Input:** User Request, Project Context, Memories, Lessons
**Output:** `implementation_plan.md`, `architecture.mermaid`
- Use for initial project setup
- Use for major feature planning
- Use for analyzing large codebases

### 2. The "Engineer" Workflow (Execution Phase)
**Model:** Claude 3.5 Sonnet / Opus 4.5 (Thinking)
**Input:** `implementation_plan.md`, Specific Files
**Output:** Code Implementation, Debugging, Refactoring
- Use for writing core logic
- Use for complex algorithms
- Use for security-critical code

### 3. The "Junior" Workflow (Task Phase)
**Model:** Gemini 3 Flash / Pro (Low)
**Input:** Specific Task, Single File
**Output:** Simple Functions, Regex, text processing
- Use for generating boilerplate
- Use for quick one-off scripts
- Use for formatting/linting fixes

## 🔄 Transition Protocol

When switching phases, ensure context is passed effectively:

1. **Plan -> Code**: The Planner (Gemini) produces a detailed `implementation_plan.md`. The Engineer (Claude) reads this plan to execute.
2. **Code -> Task**: The Engineer (Claude) identifies simple repetitive tasks and delegates them to the Junior (Flash).
3. **Verify**: The Engineer (Claude) or Planner (Gemini) reviews the final output.
