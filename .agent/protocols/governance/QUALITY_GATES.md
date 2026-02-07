# 🚦 Mandatory Quality Gates

> [!IMPORTANT]
> These gates MUST be verified before ANY code execution or significant plan approval.

## 🧠 Cognitive Gates
- **Thought Check ✅**: Used `sequential-thinking`?
    - **Ultra/Sovereign**: 8+ thoughts (Deep Analysis)
    - **Moderate**: 5+ thoughts (Balanced)
    - **Guided**: 3+ thoughts (Quick Context)
- **Research Check ✅**: Verified facts via `perplexity-ask`?
    - Required for all new infrastructure, public APIs, and unknown errors.

## 📖 Knowledge Gates
- **Lesson Check ✅**: Scanned `.agent/lessons/README.md` and cited IDs?
    - All plans must reference at least one relevant lesson or justify why none apply.

## 🤝 Interaction Gates
- **Lock-on-Plan ✅**: Halting for explicit user "GO" command for any plan.
- **Analogy-First ✅**: Every technical plan preceded by a non-technical analogy.

## 🛠️ Technical Gates (PowerShell)
- **Verb-Noun Check ✅**: Using approved verbs only?
- **Universal Audit ✅**: Run `/universal-audit` for any new module/function.
- **Pester Protocol ✅**: Created Pester 5 tests for logic changes?
