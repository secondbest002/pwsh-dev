# 🤖 Agentic Model Selection Guide

> "Choose the right tool for the job — like picking the right car for the journey."

This guide helps you select the optimal AI model based on your task type.

---

## ⚡ Quick Decision Table

| Task Type | Recommended Model | Why |
|:---|:---|:---|
| 🔧 **Complex Debugging** | Claude Opus 4.5 (Thinking) | Best reasoning, remembers rules |
| 📐 **Multi-Phase Projects** | Claude Opus 4.5 (Thinking) | 30+ hour continuity |
| 🔒 **Security Audit** | Claude Opus 4.5 (Thinking) | Deep analysis, low hallucination |
| 💻 **Everyday Coding** | Claude Sonnet 4.5 (Thinking) | Good speed/quality balance |
| ✏️ **Quick Edits / Q&A** | Claude Sonnet 4.5 | Fast, responsive |
| 📚 **Research (Long Docs)** | Gemini 3 Pro (High) | 1M token context |
| 🖼️ **Image-to-Code** | Gemini 3 Pro (High) | Multimodal strength |
| ⚡ **Rapid Prototyping** | Gemini 3 Flash | Fastest (needs clear guidance) |
| 🔐 **Privacy-Sensitive** | GPT-OSS 120B | Self-hostable |

---

## 🏆 Model Tiers

### Tier 1: Premium (Slow but Best)
- **Claude Opus 4.5 (Thinking)** — The "wise senior architect"

### Tier 2: Balanced (Quality + Speed)
- **Claude Sonnet 4.5 (Thinking)** — The "reliable engineer"
- **Claude Sonnet 4.5** — The "quick helper"
- **Gemini 3 Pro (High)** — The "memory expert" (⚠️ inconsistent)
- **GPT-OSS 120B** — The "private consultant"

### Tier 3: Fast (Speed Over Accuracy)
- **Gemini 3 Pro (Low)** — The "quick lookup"
- **Gemini 3 Flash** — The "speedster" (⚠️ needs firm guidance)

---

## ⚠️ Model Considerations

### Gemini 3 Flash
> [!CAUTION]
> **Known Issues**: May rush through complex tasks. Works best with clear, specific instructions.
> **Best For**: Rapid prototyping, simple tasks, when speed is critical

### Gemini 3 Pro (High)
> [!WARNING]
> **Known Issues**: 18% hallucination on recent topics, may bring context from previous conversations.
> **Best For**: Long document processing, image-to-code, research with verification

### Claude Models
> [!TIP]
> **Strengths**: Strong reasoning, low hallucination, excellent context retention.
> **Best For**: Complex debugging, multi-phase projects, security-critical work

---

## 🔒 Governance System

The `.agent/models` directory now includes **three-tier enforcement**:

| Layer | Type | Description |
|:---|:---|:---|
| SOFT | Static | Markdown rules in `.agent/rules/*.md` - aspirational |
| DYNAMIC | Context | `context_injector.py` - task/module-aware rule injection |
| HARD | Runtime | `model_validators.py` - VerbNoun, EXVS, ErrorHandling |

### CLI Commands
```bash
# Get context rules for a task
python .agent/sdk/AgentSDK.py governance-inject --task-type scaffold --module EmptyX.Downloader

# Validate PowerShell code
python .agent/sdk/AgentSDK.py governance-validate --file ./MyScript.ps1

# Get model policy
python .agent/sdk/AgentSDK.py governance-policy --model gemini-3-flash
```

### PowerShell Cmdlets
```powershell
. .agent/sdk/Get-AgentContext.ps1
Get-AgentContext -TaskType scaffold -Module EmptyX.Downloader

. .agent/sdk/Test-AgentCompliance.ps1
'function badName { }' | Test-AgentCompliance

. .agent/sdk/Get-AgentPolicy.ps1
Get-AgentPolicy -Model gemini-3-flash
```

### Key Files
- `model-policies.json` - Structured enforcement rules per model
- `context_injector.py` - Dynamic rule injection engine
- `model_validators.py` - Runtime compliance validators

---

## 📖 Detailed Profiles
See [model-profiles.md](./model-profiles.md) for comprehensive specifications.

