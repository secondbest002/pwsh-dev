# Mandatory Quality Gates

> [!IMPORTANT]
> These gates MUST be verified before ANY code execution or plan approval.

## Cognitive Gates
- Thought Check: Used `sequential-thinking`?
  - Ultra/Sovereign: 8+ thoughts
  - Moderate: 5+ thoughts
  - Guided: 3+ thoughts
- Research Check: Verified facts via `perplexity-ask`? (Required for new infra/APIs/unknowns)

## Knowledge Gates
- Lesson Check: Scanned `.agent/lessons/README.md` and cited IDs?

## Interaction Gates
- Lock-on-Plan: Halted for explicit user "GO" command for any plan.
- Analogy-First: Technical plans preceded by a non-technical analogy.

## Technical Gates 
- Verb-Noun Check: Approved verbs only.
- Universal Audit: Run `/universal-audit` for new modules.
- Pester Protocol: Pester 5 tests created for logic changes.
