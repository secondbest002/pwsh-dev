---
description: Research & Discovery (Pre-Planning)
---

# 🔍 Workflow: Discovery (Pre-Planning Research)

Use this workflow **BEFORE** creating an implementation plan to gather requirements, assess user capabilities, and research technical feasibility.

## Steps

### 1. Goal Clarification
- Ask: "What is the ultimate goal of this feature/change?"
- Ask: "What are the 'Must-Haves' vs. 'Nice-to-Haves'?"
- Determine the scope: Is this a hotfix, a feature addition, or a full refactor?

### 2. User & Environment Assessment
- **Skill Level Check**: If unknown, ask about the user's comfort level with the relevant technologies (e.g., "How comfortable are you with Async/Await patterns?").
- **Infrastructure Check**: Verify existing tools/modules (e.g., "Do we have `EmptyX.AgentSDK` installed?", "Is this for PowerShell Core or Windows PowerShell?").

### 3. Technical Research
- **Internal Audit**:
    - Search the codebase for similar existing implementations (don't reinvent the wheel).
    - Check `.agent/lessons/README.md` for relevant past lessons.
- **External Research**:
    - Use `perplexity-ask` to find libraries, APIs, or patterns that solve the problem.
    - **Temporal Anchor**: Ensure search queries target "Late 2025 / Early 2026" standards (e.g., "latest PowerShell 7.5 features for X").
    - **Polyglot Deep Dive (Optional)**: If the topic is complex (e.g., "OAuth2 flow for X"), use the `polyglot-researcher` skill.
        1. Generate a prompt for Kimi/Gemini.
        2. Paste the response into `.agent/research_handoff.md`.
        3. Synthesize findings into the plan.
    - Verify library compatibility with the user's OS and environment.

### 4. Feasibility Report
- Summarize findings in the chat (or a temporary markdown artifact if complex).
- **Gap Analysis**: Identify any missing prerequisites (e.g., API keys, dependencies, knowledge gaps).
- **Risk Assessment**: specific risks (e.g., "This API has strict rate limits", "This library is deprecated").

### 5. Pre-Plan Recommendation
- Propose a high-level approach based on the User Assessment.
    - *Example*: "Given your preference for stability, I recommend Approach A over the bleeding-edge Approach B."
- Ask: "Does this approach align with your expectations? Should we proceed to detailed planning?"
