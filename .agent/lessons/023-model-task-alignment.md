# Lesson 023: Model-Task Alignment

> "Choose the right tool for the job."

## The Trap (Jebakan)

Using the wrong AI model for the task:
- Using a **fast/cheap model** (Gemini Flash) for complex debugging → creates more bugs
- Using a **premium/slow model** (Claude Opus) for simple Q&A → wastes time and quota
- Using an **inconsistent model** (Gemini Pro) for critical decisions → hallucination risk

## The Solution

Match model tier to task criticality:

| Task Type | Model Tier | Recommended |
|:---|:---|:---|
| Complex Debug, Multi-Phase, Security | 🏆 Premium | Claude Opus 4.5 (Thinking) |
| Everyday Coding, Refactoring | 🥈 Balanced | Claude Sonnet 4.5 (Thinking) |
| Quick Edits, Q&A | 🥈 Balanced | Claude Sonnet 4.5 |
| Research, Long Docs | 🥈 Balanced | Gemini 3 Pro (High) ⚠️ |
| Rapid Prototyping | ⚡ Fast | Gemini 3 Flash ⚠️ |

## The Why (Analogy)

*"Choosing an AI model is like renting a car for a trip:"*

- 🏎️ **Sports car (Flash)**: Fast but hard to control — great for joy rides, terrible for moving furniture
- 🚙 **SUV (Opus)**: Slow but reliable — handles any terrain, worth the rental cost
- 🚗 **Sedan (Sonnet)**: Good balance — your daily driver

**Don't use a motorcycle to haul construction materials, and don't rent an 18-wheeler to pick up groceries.**

## Reference

See [`.agent/models/README.md`](../models/README.md) for detailed model profiles.
