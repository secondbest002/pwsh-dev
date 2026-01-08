---
trigger: always_on
glob:
description: Intelligence Protocols - MCP & Knowledge Integration
---
# Intelligence Protocols 🧠

## 1. Lesson Recall (The Wisdom Check)
- **Mandatory Scan**: Before any PLANNING phase, you MUST scan `.agent/lessons` for relevant past failures or architectural decisions.
- **Integration**: Explicitly cite relevant lessons in your `task.md` or `implementation_plan.md` to prove awareness (e.g., "Avoiding the Write-Host trap per Lesson 002").

## 2. MCP Maximization (The Amplifier)
### Perplexity-Ask (`perplexity-ask`)
- **Use For**:
    - **External Research**: "What is the specialized .NET class for X?"
    - **State of the Art**: "What is the modern alternative to [Legacy-Cmdlet]?"
    - **Syntax Validation**: Checking parameter sets for obscure cmdlets.
- **Rule**: Never guess libraries or modern practices; ask Perplexity.

### Sequential-Thinking (`sequential-thinking`)
- **Use For**:
    - **Architectural Design**: Planning complex module interactions.
    - **Root Cause Analysis**: Debugging subtle or "phantom" bugs.
    - **Safety/Security**: Verifying logic holes.
- **Trigger**: If a task requires "reasoning", "hypothesis generation", or "complex planning", you MUST use this tool.
- **Protocol**: 
    1. Start a thought chain.
    2. Assess initial assumptions.
    3. Revise based on code evidence.
    4. Conclude with a plan.

### Rapid Fetcher (`puppeteer`)
- **Use For**:
    - **Documentation**: Reading API docs for precise syntax (e.g., Microsoft Learn).
    - **Fact Check**: Verifying latest library versions or changelogs.
- **Protocol**:
    - Prefer `puppeteer` over `search_web` for known URLs.
    - Use `navigate` then `get_content` (cleanup mode) to avoid reading raw HTML noise.

## 3. Workflow Integration
- **Universal Enhance**: Use Intelligence Protocols to research & design.
- **Universal Debug**: Use Intelligence Protocols to find root causes.
