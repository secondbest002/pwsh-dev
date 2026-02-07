---
description: Extract wisdom from coding sessions and codify it into the Agent's long-term memory.
---
# Workflow: Universal Learn (The Scholar) 🎓

**Goal:** Transform temporary session experience into permanent "Wisdom" (`.agent/lessons`).
**Iconography:** 🎓 (Scholar), 🧠 (Wisdom), 📚 (Library)

## Trigger
Run this workflow **after** a significant Success (feature completion) or Failure (complex debugging session), or when triggered by `wrap-up`.

## Steps

### 1. Retrospective Analysis (The Mirror)
- **Input**: specific focus on `.agent/temp/session_context.md` if it exists.
- **Scan History**: Review the `task.md` and conversation history.
- **Identify Traps**: Did we hit a "Phantom Bug"? Did `Write-Host` break a pipeline?
- **Identify Patterns**: Did a specific architecture (e.g., "Event Bus") make life easier?

### 2. Wisdom Extraction
- **Deep Reasoning**: Trigger `sequential-thinking` to generalize the specific event into a Universal Rule.
    - *Specific*: "Get-TikTok failed because the array was fixed size."
    - *General*: "Avoid `+=` on arrays; use `[System.Collections.Generic.List[T]]`."

### 3. Codification (The Scroll)
- **Draft Lesson**: Create a new file in `.agent/lessons/XXX-slug-name.md`.
- **Format**:
    ```markdown
    # Lesson XXX: [Title]
    ## The Trap
    [Description of the anti-pattern]
    ## The Solution
    [The robust pattern]
    ## The Why
    [Deep reasoning/Analogy]
    ```
- **Naming**: Increment the number specific to the topic (or use next available global integer).

### 4. Integration (The Synapse)
- **Rules Update**: If the lesson is Critical (Safety/Security), allow the Agent to propose an update to `.agent/rules`.
- **Blueprint Evolution**: 
    - Review any "Dynamic Probes" (custom questions) used during the session's `/universal-blueprint` phase.
    - If a question proved pivotal in clarifying requirements, propose adding it to `blueprint_questions.json`.
- **Verify**: Read the new lesson file and updated resources to ensure integrity.

---
> "The only true error is the one from which we learn nothing."
