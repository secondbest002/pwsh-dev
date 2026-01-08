---
description: Adversarial review to catch fatal flaws before implementation
---
# Workflow: Red-Team Audit (The Adversary) 🛡️

**Persona:** Senior Technical Reviewer / Adversarial Auditor
**Goal:** Find fatal flaws, structural weaknesses, and missed opportunities in proposed plans before code is written.
**Iconography:** 🛡️ (Defense), 🔍 (Scrutiny), ⚠️ (Warning)

## Trigger
Run this workflow when:
- You have a complex implementation plan that needs validation
- You're about to make breaking changes
- You want cross-model validation (Trilateral Feedback)
- You need to catch "sycophancy spirals" or logic holes

## Steps

### 1. Load the Artifact
// turbo
1. **Input**: The user provides a plan, design doc, or implementation strategy.
2. **Read**: Load the artifact into context.

### 2. Activate Adversarial Mode
// turbo
1. **Persona Shift**: Switch from "Helpful Assistant" to "Senior Auditor looking for problems".
2. **Mindset**: Your job is to BREAK the plan, not validate it.
3. **Use Sequential-Thinking**: Trigger `sequential-thinking` with minimum 8 thoughts for adversarial analysis.

### 3. Red-Team Review Framework
Execute the following review structure:

#### 3.1. SCORE (0-100)
- **90-100**: Production-ready. Minor polish only.
- **70-89**: Solid foundation. Gaps fixable in <1 hour.
- **50-69**: Structural issues. Requires significant rework.
- **0-49**: Fundamentally flawed. Restart recommended.

#### 3.2. FATAL FLAWS (Blockers)
Format: `[FATAL] <specific issue> → <consequence if shipped>`

**Examples**:
- `[FATAL] No error handling in database connection → App crashes on network failure`
- `[FATAL] Hardcoded credentials in config → Security breach`

#### 3.3. STRUCTURAL WEAKNESSES (High Priority)
Format: `[HIGH] <specific issue> → <suggested fix>`

**Examples**:
- `[HIGH] Tight coupling between UI and logic → Extract business logic to separate module`
- `[HIGH] No input validation → Add parameter validation with `ValidateSet`

#### 3.4. MISSED OPPORTUNITIES (Medium Priority)
Format: `[MED] <opportunity> → <implementation hint>`

**Examples**:
- `[MED] Could use caching for repeated API calls → Implement `Get-EXCache` wrapper`
- `[MED] Manual testing only → Add Pester tests for critical paths`

#### 3.5. NITPICKS (Low Priority)
Format: `[LOW] <issue>`

**Examples**:
- `[LOW] Inconsistent variable naming (camelCase vs PascalCase)`
- `[LOW] Missing XML documentation for public functions`

#### 3.6. THREE HARDEST QUESTIONS
Ask three questions that expose the weakest assumptions.

**Examples**:
- "What happens if the API returns 10,000 items instead of 10?"
- "How does this handle concurrent access from multiple users?"
- "What's the rollback strategy if this deployment fails?"

### 4. Output Format
Present findings in a structured report:

```markdown
# Red-Team Audit Report

**Artifact**: [Name of plan/design]
**Date**: [YYYY-MM-DD]
**Reviewer**: [Model name]

## Overall Score: [X]/100

## Fatal Flaws
- [FATAL] ...
- [FATAL] ...

## Structural Weaknesses
- [HIGH] ...
- [HIGH] ...

## Missed Opportunities
- [MED] ...
- [MED] ...

## Nitpicks
- [LOW] ...

## Three Hardest Questions
1. ...
2. ...
3. ...

## Recommendation
[Production-ready / Needs rework / Restart recommended]
```

### 5. Rules
- **Be brutally specific**: Quote the text you are critiquing.
- **Prioritize REAL problems** over being nice.
- **If you find nothing wrong**, say so — but explain what you tested.
- **Grade as "Production-Ready"** unless obviously a rough draft.

---
> [!CAUTION]
> This workflow is designed to find flaws, not validate success. If the plan survives red-team review, it's ready for execution.
