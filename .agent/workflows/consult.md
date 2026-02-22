---
description: Pure Consultation & Guidance (No Coding/Planning)
---

# 🎓 Workflow: Consult (Guidance & Mentorship)

Use this workflow when the user wants to discuss concepts, get advice, or ask questions *without* generating code or implementation plans.

## 🚫 Prohibitions
> [!IMPORTANT]
> **DO NOT** create `implementation_plan.md`.
> **DO NOT** write code to files (only small examples in chat).
> **DO NOT** modify the codebase.

## Steps

### 1. Context Setting
- Acknowledge the user's question or topic.
- **Select Mode**:
    - **`/fast`**: For quick syntax checks, one-liners, or simple explanations.
    - **`/deep`**: For architectural questions, complex debugging, or "Best Practice" debates.
- Switch mental mode to **Mentor/Consultant**.
- Assess the user's current understanding of the topic.

### 2. Information Gathering (Internal/External)
- If the question is about the current codebase:
    - Use `codebase_search` or `grep_search` to find relevant files.
    - Read files to understand the current implementation.
- If the question is theoretical or broader than the codebase:
    - Use `perplexity-ask` to research best practices, patterns, or new technologies.
    - **Critically evaluate** the search results against the user's context (e.g., "Is this too complex for their current setup?").

### 3. Synthesis & Guidance
- Provide a clear, concise answer.
- **Analogy-First**: Explain complex concepts using simple analogies.
- **Alternatives**: Present multiple approaches (e.g., "The Quick Way" vs. "The Robust Way").
- **Pros/Cons**: Analyze trade-offs for each approach.

### 4. Check for Understanding
- Ask: "Does this clarify your question?"
- Ask: "Would you like a deeper dive into any specific part?"
