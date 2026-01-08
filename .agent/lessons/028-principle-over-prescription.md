# Lesson 028: Principle Over Prescription

**Category**: System Design / Agent Governance  
**Severity**: High  
**Date**: 2026-01-08

---

## The Trap

Creating **model-specific enforcement rules** that prescribe exact behavior for each AI model:
- "Gemini Flash MUST use 10 thoughts for architectural tasks"
- "Gemini Pro MUST use perplexity-ask for post-2024 facts"
- "Claude can use judgment"

This creates a **three-tier strictness system** (Ultra-Strict / Moderate-Strict / Guided) that seems logical - compensate for each model's weaknesses with specific rules.

**Why This Fails**:
1. **Complexity Overhead**: Agent must detect model, check tier, enforce different rules
2. **Rigid Enforcement**: Prescriptive rules ("ALWAYS 10 thoughts") don't adapt to actual task needs
3. **User Friction**: User must remember which model has which rules
4. **Maintenance Burden**: Every new model needs tier assignment
5. **False Precision**: Assumes we can perfectly predict what each model needs

**Real-World Evidence**: User feedback after implementing model-specific protocols (Lesson 027):
> "tiered strict dan model protocol tidak bekerja dengan baik" (tiered strictness and model protocols don't work well)

---

## The Solution

Replace **prescriptive, model-specific rules** with **universal principles + self-enforced quality gates**:

### Instead of Model-Specific Tiers:
```
❌ Ultra-Strict (Flash): ALWAYS 10/6/4 thoughts
❌ Moderate-Strict (Pro): REQUIRED for complex tasks
❌ Guided (Claude): Recommended only
```

### Use Universal Quality Gates:
```
✅ ALL models: Check 4 gates before coding
   - Thought Check: 8-10 (complex), 5-7 (medium), 3-4 (simple)
   - Research Check: perplexity-ask if post-2024 or obscure
   - Lesson Check: scan .agent/lessons
   - Plan Approval Check: user approval required
```

**Key Difference**: Rules adapt to **TASK COMPLEXITY**, not **MODEL TYPE**.

---

## The Why

### Analogy: Speed Limits

**Model-Specific Approach** (Prescriptive):
> "Ferraris must drive at 60mph max (because they're fast and dangerous)"  
> "Toyotas can drive at 80mph (because they're reliable)"  
> "Volvos can drive at 100mph (because they're safe)"

This is COMPLEX and WEIRD. Who enforces this? How do you remember which car has which limit?

**Principle-Based Approach** (Universal):
> "School zones: 20mph (all cars)"  
> "Residential: 40mph (all cars)"  
> "Highway: 100mph (all cars)"

This is SIMPLE and LOGICAL. The rule adapts to **CONTEXT** (road type), not **VEHICLE** (car brand).

### Why Universal Principles Win

1. **Simpler Mental Model**: One set of rules, not three
2. **Context-Adaptive**: Thought count varies by task complexity, not model
3. **Self-Enforcing**: Agent audits itself against principles
4. **Maintainable**: No model detection logic to update
5. **User-Friendly**: Same expectations across all models

---

## Implementation Pattern

### Before (Prescriptive)
```markdown
## Model-Specific Protocols

### Ultra-Strict Mode (Gemini Flash)
- MANDATORY: sequential-thinking (10/6/4 min thoughts)
- MANDATORY: perplexity-ask for ALL external facts
- MANDATORY: puppeteer for critical docs

### Moderate-Strict Mode (Gemini Pro)
- REQUIRED: sequential-thinking (8/5 min thoughts) for complex
- REQUIRED: perplexity-ask for post-2024 facts

### Guided Mode (Claude)
- RECOMMENDED: Use judgment
```

### After (Principle-Based)
```markdown
## Core Principles

1. **Serenity**: Calm, breathable, analogies first
2. **Safety**: Think before acting, preserve history
3. **Wisdom**: Learn from mistakes, cite lessons
4. **Collaboration**: Bilingual, mentor mode, options
5. **Quality**: Proper architecture, no shortcuts

## Quality Gates (Universal)

Before ANY code execution:
✅ Thought Check: Used sequential-thinking? (8-10/5-7/3-4 by complexity)
✅ Research Check: Verified facts via perplexity-ask? (if applicable)
✅ Lesson Check: Scanned .agent/lessons?
✅ Plan Approval Check: User approved?
```

---

## Related Lessons

- **Lesson 027**: AI Quality Enforcement (the prescriptive approach we evolved from)
- **Lesson 003**: Monolith Architecture (similar pattern - split complex into modular)
- **Lesson 005**: Automation Safety (throttle based on context, not fixed rules)

---

## When to Use This Pattern

**Favor Principle-Based When**:
- Building systems for multiple users/models/contexts
- Rules need to adapt to varying complexity
- Maintenance burden of prescriptive rules is high
- User needs simple, memorable guidelines

**Prescriptive Rules Are OK When**:
- Safety-critical (e.g., "NEVER delete production data")
- Legal compliance (e.g., "MUST encrypt PII")
- Single, well-defined context (e.g., "This script ALWAYS runs at 2am")

---

## Success Metrics

After refactoring from model-specific to principle-based:

✅ **Reduced Complexity**: 4 governance protocols vs 6 (consolidated)  
✅ **Simpler Workflows**: engage-protocols workflow 50% shorter  
✅ **Universal Application**: Same rules work for all models  
✅ **User Satisfaction**: "kita buat mereka menjadi lebih general dan universal" (make them more general and universal)  
✅ **Maintainability**: No model detection logic to maintain

---

## The Core Wisdom

> **"Enforce quality through universal principles and self-audited gates, not model-specific prescriptive rules. Rules should adapt to task complexity, not model type."**

Think principles (WHY), not prescriptions (HOW).

---

## Bonus: EXVS Integration Lesson

**Secondary Trap**: Using EXVS (Rich terminal output) for workflow outputs because "it looks nice".

**The Problem**:
- Workflows = agent-to-human metadata (status, checklists)
- EXVS = end-user facing module output (Get-TikTok results)
- Different audiences, different needs

**The Solution**: Keep EXVS in module code only, use simple markdown for workflows.

**Why**: Workflows need CLARITY and SPEED, not fancy rendering. Plain text is faster to scan.
