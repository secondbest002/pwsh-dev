---
name: polyglot-researcher
description: Master skill for utilizing external AI models (Kimi K2.5, ChatGPT, Perplexity) as specialized research units. Includes the Research Handoff protocol for contextual persistence.
---

# Polyglot Researcher

Antigravity leverages external "Super-Models" for tasks requiring massive context windows, deep reasoning, or web search capabilities.

## The Specialist Roster

### 1. Kimi k2.5 (The Deep Thinker)
- **Role**: Deep Reasoning, Complex Architecture, Visual Debugging.
- **Strengths**: Chain of Thought (CoT), 256k Context, Vision-to-Code.
- **Best For**: "How do I architect X?", "Critique my code", "Visual TUI debugging".

### 2. Standard Search (Perplexity/Bing)
- **Role**: Fact Checker, Quick Docs.
- **Best For**: "Latest syntax for X", "Find this error code".

## The "Research Handoff" Protocol

To ensure no insight is lost between models, we use a dedicated buffer:

1.  **Buffer File**: `.agent/research_handoff.md`
2.  **Workflow**:
    - **Step 1**: Antigravity generates a **Targeted Research Prompt**.
    - **Step 2**: User copies the prompt to the external model (e.g., Kimi).
    - **Step 3**: User pastes the external model's response into `.agent/research_handoff.md`.
    - **Step 4**: Antigravity reads the buffer to synthesize planning material.

## Prompt Strategies

### Strategy A: The Deep Dive (Kimi Thinking)
> "Activate Thinking Mode. **Current Context: Late 2025 / Early 2026.** I need a deep architectural analysis of [Topic]. Context: [Local Constraints]. Goal: [Specific Outcome]. Reason step-by-step through constraints, trade-offs, and implementation details."

### Strategy B: The Harsh Critic (Kimi Thinking)
> "Activate Thinking Mode. **Current Context: Late 2025 / Early 2026.** Adopt the persona of a Senior Security Engineer. Review the following code for Logic Gaps, Security Flaws, and Performance Bottlenecks. Be extremely critical. Code: [Snippet]"

### Strategy C: The Gemini Architect (Gemini Pro)
**Resource**: [Gemini Optimized Prompt](file:///c:/Users/firda/Documents/PowerShell/.agent/resources/prompts/gemini_optimized.md)

### Strategy D: The Moonshot Auditor (Kimi)
**Resource**: [Kimi Optimized Prompt](file:///c:/Users/firda/Documents/PowerShell/.agent/resources/prompts/kimi_optimized.md)

## Implementation Rules
1.  **Iterative Synthesis**: Don't just read the response; challenge it. If Kimi suggests X, ask Antigravity to verify X against local Pester tests.
2.  **Context Hygiene**: Clear the `research_handoff.md` file after the objective is completed to prevent context pollution.

> [!TIP]
> Use this skill for complex unknowns. External models are our "super-computers" for reasoning.
