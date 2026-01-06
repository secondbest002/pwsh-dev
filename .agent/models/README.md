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
| ⚡ **Rapid Prototyping** | Gemini 3 Flash | Fastest (⚠️ needs guidance) |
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

## ⚠️ Warning Notes

### Gemini 3 Flash
> [!CAUTION]
> **Known Issues**: Rushes through phased execution, may create new bugs when debugging.
> **Mitigation**: Use explicit phase instructions, set `thinking_level` to `medium/high`.

### Gemini 3 Pro (High)
> [!WARNING]
> **Known Issues**: 18% hallucination on recent topics, brings context from previous conversations.
> **Mitigation**: Double-check facts, use for research not critical decisions.

---

## 📖 Detailed Profiles
See [model-profiles.md](./model-profiles.md) for comprehensive specifications.
