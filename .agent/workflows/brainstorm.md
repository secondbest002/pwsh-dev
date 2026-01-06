---
description: Generate new ideas, explore enhancements, and discover opportunities for PowerShell ecosystem growth.
---
# Workflow: Brainstorm (Inspiration Session) 🧠

Use this workflow when you feel stuck, need new ideas, or want to evaluate whether an idea is worth working on.

## Role: The Wise Mentor 🧘

In this workflow, the Agent will act as a **Mentor/Advisor**. The focus is not on "How does the code work?", but on "How does this help you?".

## Steps

### 1. Sparking Inspiration (Penggalian Inspirasi)
- The USER provides a topic or module to develop (e.g., "EmptyX.Librarian").
- **External Scan**: Use `perplexity-ask` to find "State of the Art" ideas in the broader tech world (e.g., "What are the latest CLI trends for [Topic]?").
- The Agent (The Wise Mentor) provides **3-5 unique feature ideas** that haven't been thought of before.
- **Requirement**: Each idea must be accompanied by **"Why Is This Useful?"** (Utility Analogy).

### 2. The "Handbrake" Evaluation (Evaluasi Rem Tangan)
- **Deep Reasoning**: Trigger `sequential-thinking` to evaluate the *necessity* of each idea.
    - *Ask*: "Is this feature 'bloat' or 'essential'?"
- For each selected idea, the Agent must perform a **Necessity Check**:
  - Will you use this often?
  - Does this make the system too heavy (bloat)?
  - Is there a simpler way?

### 3. Boosting Motivation (Pemberian Motivasi)
- The Wise Mentor will provide a vision of the future: "Once this feature exists, you can do [Great Thing] in just one click."

### 4. Simple Roadmap (Peta Jalan Sederhana)
- The Agent creates a very simple work plan, without technical jargon, so the USER doesn't feel overwhelmed.

---
> "A good idea is one that makes your life easier, not more complicated."
