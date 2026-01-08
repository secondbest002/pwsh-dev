# Agent System Cheatsheet 📖

Quick reference for commands, workflows, and quality gates.

## 🚦 Quality Gates (The "Must-Pass" Checklist)
Before typing `Execute Phase X`, ensure:
- ✅ **Thought Check**: Did you use `sequential-thinking`? (8+ for complex)
- ✅ **Research Check**: Did you verify facts via `perplexity-ask`?
- ✅ **Lesson Check**: Did you scan `.agent/lessons/README.md`?
- ✅ **Plan Approval Check**: Did the user approve the plan?

## 🛠️ Workflows
| Command | Purpose |
| :--- | :--- |
| `/engage-protocols` | Initialize session, load rules & lessons. |
| `/universal-scaffold` | Create new modules or functions. |
| `/universal-debug` | Root-cause analysis and bug fixing. |
| `/universal-test` | Run Pester 5 tests and validation. |
| `/universal-enhance` | Implement new features or improvements. |
| `/universal-learn` | Extract wisdom and update knowledge base. |
| `/emergency-stop` | **🛑 STOP EVERYTHING** and quarantine session. |
| `/wrap-up` | Formalize end of session (Clean, Doc, Commit). |

## 🧠 Structured Memory
- **Save**: `python AgentSDK.py memory-save --focus "..." --status "..."`
- **Recall**: `python AgentSDK.py memory-get`

> [!TIP]
> Use analogies when explaining complex code. It keeps the energy serene and the understanding high.
