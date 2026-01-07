# 🤖 Agentic Model Selection Guide

> "Choose the right tool for the job — like picking the right car for the journey."

This guide helps you select the optimal AI model based on your task type.

---

## ⚡ Quick Decision Table

| Task Type | Recommended Model | Strictness Level | Why |
|:---|:---|:---|:---|
| 🔧 **Complex Debugging** | Claude Opus 4.5 (Thinking) | 🟢 Guided | Best reasoning, remembers rules |
| 📐 **Multi-Phase Projects** | Claude Opus 4.5 (Thinking) | 🟢 Guided | 30+ hour continuity |
| 🔒 **Security Audit** | Claude Opus 4.5 (Thinking) | 🟢 Guided | Deep analysis, low hallucination |
| 💻 **Everyday Coding** | Claude Sonnet 4.5 (Thinking) | 🟢 Guided | Good speed/quality balance |
| ✏️ **Quick Edits / Q&A** | Claude Sonnet 4.5 | 🟢 Guided | Fast, responsive |
| 📚 **Research (Long Docs)** | Gemini 3 Pro (High) | 🟡 Moderate-Strict | 1M token context |
| 🖼️ **Image-to-Code** | Gemini 3 Pro (High) | 🟡 Moderate-Strict | Multimodal strength |
| ⚡ **Rapid Prototyping** | Gemini 3 Flash | 🔴 Ultra-Strict | Fastest (strict rules enforce quality) |
| 🔐 **Privacy-Sensitive** | GPT-OSS 120B | 🟢 Guided | Self-hostable |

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

## ⚠️ Warning Notes

### Gemini 3 Flash
> [!CAUTION]
> **Known Issues**: Rushes through phased execution, may create new bugs when debugging.
> **Mitigation**: 🔴 **Ultra-Strict Mode** enforced — mandatory `sequential-thinking` (10/6/4 min thoughts) and `perplexity-ask` for all external facts. See [50-model-specific-protocols.md](../rules/50-model-specific-protocols.md).

### Gemini 3 Pro (High)
> [!WARNING]
> **Known Issues**: 18% hallucination on recent topics, brings context from previous conversations.
> **Mitigation**: 🟡 **Moderate-Strict Mode** enforced — mandatory `perplexity-ask` for post-2024 facts, `sequential-thinking` for architectural decisions. See [50-model-specific-protocols.md](../rules/50-model-specific-protocols.md).

---

## 📖 Detailed Profiles
See [model-profiles.md](./model-profiles.md) for comprehensive specifications.
