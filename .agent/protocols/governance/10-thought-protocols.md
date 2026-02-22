---
trigger: complex_tasks
priority: critical
description: Governance Standard - No Action Without Reason
---

# Protocol 05: Cognitive Standards

## The Cardinal Rule
For any task rated Complexity 4 or higher, you MUST perform a `sequential-thinking` trace BEFORE issuing any `run_command` or `write_to_file`.

## 1. Work Classifications

### Deep Work (Complexity 4-10)
*Requires `cognitive-reasoning` skill.*
- Architecture, Debugging, Security, New Features.
- Requirements: Min 6 thoughts in `sequential-thinking`. Min 1 Verification Query (`perplexity-ask`) unless 100% confident.

### Shallow Work (Complexity 1-3)
*Standard processing allowed.*
- Formatting, Simple Retrieval, Minor Edits.
- Requirements: Standard concise reasoning is sufficient.

## 2. The Stop & Search Gate
HALT AND RESEARCH IF:
1. Encountering an unseen error message.
2. Interacting with an unloaded/unknown library.
3. Discovering a conflict between user plan and known facts.

## 3. Self-Correction Mandate
If initial assumptions are wrong during `sequential-thinking`:
1. Acknowledge error explicitly.
2. Pivot approach.
3. Document correction factor.

## 4. Failure State
If problem remains unsolved after 2 attempts:
1. Halt Execution.
2. Trigger `perplexity-ask` with exact error log + snippet.
3. Re-evaluate hypothesis completely.
