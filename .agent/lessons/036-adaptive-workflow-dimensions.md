# Lesson 036: Adaptive Workflow Dimensions

## The Trap
Agentic workflows (LLM-guided scripts) often suffer from "Workflow Bloat" — where every minor variation (e.g., scaffolding vs auditing) becomes a separate file. This leads to:
- High maintenance overhead.
- "Decision Paralysis" for the agent (choosing between 20+ similar workflows).
- Irrelevant questions being asked of the user (e.g., asking about TUI for a logic-only task).

## The Solution
Consolidate workflows into a **Trinity** (Blueprint, Mentor, Brainstorm) using **Adaptive Dimensions**:
1.  **Dimension Probing**: Start every complex workflow with a "Context Probing" step to identify active dimensions (e.g., Logic, UI, Security).
2.  **Strict Conditional Logic**: Use `SKIP` rules in the workflow definition. If a dimension is not detected, explicitly skip its questions and artifact generation.
3.  **Role Selection**: For multi-purpose workflows (like Mentor), allow the user/context to "select a role" (Architect vs Auditor) to narrow the scope of feedback.

## The Why
Adaptive workflows reduce the "Surface Area" of the agentic system. Fewer files with smarter internal logic make the agent more accurate and the user experience feel "telepathic" by only surfacing relevant steps.
