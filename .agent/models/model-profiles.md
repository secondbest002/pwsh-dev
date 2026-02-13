# 📊 Agentic Model Profiles

Detailed specifications for each available model.

---

## 🏆 Claude Opus 4.5 (Thinking)

| Attribute | Value |
|:---|:---|
| **Provider** | Anthropic |
| **Tier** | Premium |
| **Speed** | Slow (minute-scale) |
| **Cost** | High ($15/M tokens) |
| **Context** | 200K tokens |
| **Role** | Heavy Coding & Logic |

### Strengths
- State-of-the-art debugging and code correction
- 30+ hour session continuity with thinking preservation
- Excellent multi-phase instruction following
- Lowest hallucination rate
- Deep reasoning with Extended Thinking

### Limitations
- Slowest model (extended thinking = longer wait)
- Highest token consumption
- Overkill for simple tasks

### Best For
✅ Complex debugging, multi-phase projects, security audits, architectural decisions

---

## 🥈 Claude Sonnet 4.5 (Thinking)

| Attribute | Value |
|:---|:---|
| **Provider** | Anthropic |
| **Tier** | Balanced |
| **Speed** | Medium |
| **Cost** | Medium |
| **Context** | 200K tokens |
| **Role** | Heavy Coding & Logic |

### Strengths
- Strong reasoning with Extended Thinking
- 0% code editing error rate
- Good speed/quality balance
- SWE-bench verified performance

### Limitations
- No cross-turn thinking preservation (unlike Opus)
- Less depth than Opus on complex problems

### Best For
✅ Everyday coding, medium-complexity debugging, code refactoring

---

## 🥈 Claude Sonnet 4.5

| Attribute | Value |
|:---|:---|
| **Provider** | Anthropic |
| **Tier** | Balanced |
| **Speed** | Fast |
| **Cost** | Low-Medium |
| **Context** | 200K tokens |
| **Role** | Interactive Coding |

### Strengths
- Fast and responsive
- Good for interactive sessions
- 84% token savings via context editing

### Limitations
- Less deep reasoning than Thinking variants
- Not ideal for complex multi-step tasks

### Best For
✅ Quick edits, brainstorming, simple refactors, Q&A

---

## 🥈 Gemini 3 Pro (High)

| Attribute | Value |
|:---|:---|
| **Provider** | Google |
| **Tier** | Balanced |
| **Speed** | Medium |
| **Cost** | Medium |
| **Context** | 1M tokens |
| **Role** | Planning & Strategy |

### Strengths
- Massive 1M token context window
- Strong long-term memory
- Multimodal (image-to-code)
- Good for research and long documents

### Limitations
- 18% hallucination rate on post-cutoff data
- Inconsistent instruction following
- Cross-conversation context bleed
- Brings context from previous conversations

### Best For
✅ Research, long documents, multimodal coding, knowledge-heavy tasks

> [!WARNING]
> User Experience: "Tidak sepintar Claude, inconsistent, halusinasi, tapi long-term memory kuat"

---

## 🥈 Gemini 3 Pro (Low)

| Attribute | Value |
|:---|:---|
| **Provider** | Google |
| **Tier** | Fast |
| **Speed** | Fast |
| **Cost** | Low |
| **Context** | 1M tokens |
| **Role** | Light Coding |

### Strengths
- Faster than High mode
- Same large context window
- Good for non-critical lookups

### Limitations
- Worse coherence on long files
- More hallucinations than High mode

### Best For
✅ Quick lookups, simple transforms, non-critical tasks

---

## ⚡ Gemini 3 Flash

| Attribute | Value |
|:---|:---|
| **Provider** | Google |
| **Tier** | Fast |
| **Speed** | Very Fast (218 tokens/sec) |
| **Cost** | Low |
| **Context** | 1M tokens |
| **Role** | Light Coding (Fast) |

### Strengths
- 3x faster than Pro
- Beats 2.5 Pro on 18/20 benchmarks
- Great for high-frequency iterations
- CLI agent friendly

### Limitations
- Rushes through phased execution
- Reduced spontaneity
- May create new bugs when debugging
- Needs explicit phase instructions

### Best For
✅ Rapid prototyping, CLI agents, latency-critical tasks

> [!CAUTION]
> User Experience: "Bar-bar, tidak ikut aturan, rush execution, bikin bug baru"
> **Mitigation**: Use `thinking_level: medium/high`, explicit phase stops

---

## 🔐 GPT-OSS 120B (Medium)

| Attribute | Value |
|:---|:---|
| **Provider** | OpenAI (Open Source) |
| **Tier** | Balanced |
| **Speed** | Medium |
| **Cost** | Low (self-hosted) |
| **Context** | 128K tokens |

### Strengths
- Open-source (Apache 2.0 license)
- Self-hostable for privacy
- MoE architecture (5.1B active params)
- Tool use and function calling support

### Limitations
- June 2024 knowledge cutoff
- Text-only (no multimodal)
- High VRAM needs (H100/A100)
- Lower throughput on consumer hardware

### Best For
✅ On-premises deployment, privacy-sensitive coding, experimentation
