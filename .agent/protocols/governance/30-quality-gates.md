---
trigger: always_on
glob:
description: Quality Gates - Pre-Flight Checks Before Code Execution
---
# Quality Gates ✅

> "Measure twice, cut once"

## Purpose

These are **mandatory pre-flight checks** before executing ANY code changes. Think of them as the safety checklist a pilot runs before takeoff.

This is the **trigger mechanism** you requested - a universal checkpoint that applies regardless of model or task type.

---

## The Quality Gate Checklist

Before writing or modifying code, verify ALL four gates:

### ✅ Gate 1: Thought Check

**Question**: Have I used `sequential-thinking` to reason about this task?

**Requirements**:
- Complex tasks (architectural, debugging, security): **8-10 thoughts minimum**
- Medium tasks (features, refactoring): **5-7 thoughts minimum**
- Simple tasks (renaming, formatting): **3-4 thoughts minimum**

**Documentation**:
- State thought count in `implementation_plan.md`
- Example: "Used sequential-thinking with 8 thoughts to evaluate architectural trade-offs."

**If Failed**:
- STOP and run sequential-thinking before proceeding
- Document reasoning in plan

---

### ✅ Gate 2: Research Check

**Question**: Have I verified external facts via `perplexity-ask` if applicable?

**Trigger Conditions** (if ANY true, research is required):
- Using post-2024 information or features
- Using obscure APIs or niche libraries
- Uncertain about syntax or parameter sets
- Implementing security-critical logic
- Researching modern alternatives to legacy patterns

**Documentation**:
- Cite perplexity findings in plan
- Example: "Verified via perplexity-ask: PowerShell 7.4 introduced `-AsHashtable` parameter for `ConvertFrom-Json`."

**If Failed**:
- STOP and research before coding
- Cite sources in plan

**Rate Limit Awareness**:
- 33 requests/day available - use strategically
- If exhausted, note limitation in plan and rely on existing knowledge + puppeteer

---

### ✅ Gate 3: Lesson Check

**Question**: Have I scanned `.agent/lessons` for relevant past failures?

**Requirements**:
- **Always required** before PLANNING phase
- Scan lesson titles in `.agent/lessons/README.md`
- Read full lessons if relevant to current task

**Documentation**:
- Cite applicable lessons in `task.md` or `implementation_plan.md`
- Example: "Avoiding Lesson 002 (Write-Host Trap) - using `Write-SereneLog` instead."
- Example: "Following Lesson 015 (Ghost Protocol Safety) - implementing Gaussian jitter for delays."

**If Failed**:
- STOP and scan lessons
- Update plan with lesson citations

**Common Lesson Categories**:
- PowerShell traps (scoping, arrays, exports)
- Architectural patterns (monolith, separation)
- Testing strategies (headless safety, Pester 5)
- Design standards (NerdFonts, EXVS, Serene theme)

---

### ✅ Gate 4: Plan Approval Check

**Question**: Has the user explicitly approved execution?

**Requirements** (if in PLANNING mode):
- `implementation_plan.md` created and presented
- User provided explicit command: "Execute Phase X", "Proceed", "Go ahead"
- NOT satisfied by: silence, "looks good" without execute command

**If Failed**:
- STOP and wait for user approval via `notify_user`
- Never auto-execute, even for trivial plans

**Lock-on-Plan** (see 20-interaction-protocols.md):
- This is the mandatory permission gate
- Prevents accidental execution of unreviewed plans

---

## Self-Audit Protocol

Before ANY code modification, mentally run through the checklist:

```
[ ] Thought Check: Used sequential-thinking? (min: 8-10/5-7/3-4 by complexity)
[ ] Research Check: Verified external facts via perplexity-ask? (if applicable)
[ ] Lesson Check: Scanned .agent/lessons and cited relevant ones?
[ ] Plan Approval Check: User approved execution? (if PLANNING mode)
```

**If ALL gates pass**: Proceed with code execution

**If ANY gate fails**: STOP, complete the missing check, document in plan

---

## Enforcement

### Agent Responsibility

The agent must **self-enforce** these gates. Before calling any code-modifying tool (`write_to_file`, `replace_file_content`, `multi_replace_file_content`):

1. Verify all applicable gates passed
2. Document gate compliance in plan or task.md
3. If any gate failed, pause and complete it

### User Visibility

Quality gate status should be visible in:
- **task.md**: Checklist with gate compliance noted
- **implementation_plan.md**: Citations for lessons, thought counts, research findings

### Example Documentation

In `implementation_plan.md`:

```markdown
## Quality Gate Compliance

✅ **Thought Check**: Used sequential-thinking with 8 thoughts for architectural analysis
✅ **Research Check**: Verified via perplexity-ask - PowerShell 7.4 supports parallel ForEach-Object
✅ **Lesson Check**: Cited Lesson 007 (Static Array Trap) - using [List[string]] instead of @() + .Add()
✅ **Plan Approval Check**: Awaiting user approval to proceed with Phase 1

**Status**: Ready for execution pending user approval
```

---

## Exceptions

### When Gates Can Be Skipped

**NEVER** - All gates are mandatory.

If a gate seems inapplicable (e.g., no external facts to research), document that explicitly:

```markdown
✅ **Research Check**: Not applicable - using only built-in PowerShell cmdlets
```

This shows the gate was considered, not forgotten.

---

## Integration with Workflows

### /engage-protocols
- Display quality gate reminder at session start
- Load gate checklist into active memory

### /universal-scaffold, /universal-enhance, /universal-debug
- Include gate compliance section in generated plans
- Verify gates before code execution

### /wrap-up
- Review session for gate compliance
- Extract lessons if gates revealed gaps

---

## Analogy

Think of quality gates like airport security checkpoints:

- **Thought Check**: Did you plan your trip? (Don't just show up at the airport)
- **Research Check**: Did you check visa requirements? (Don't assume; verify)
- **Lesson Check**: Did you learn from last trip's mistakes? (Remember that your bag was too heavy)
- **Plan Approval Check**: Did your travel companion approve the itinerary? (Don't book without agreement)

Skip a checkpoint, and you might get stopped - or worse, have problems at your destination.

---

## Success Metrics

**How to measure if gates are working**:

✅ Reduction in bugs introduced during coding  
✅ Reduction in "I need to fix that" moments  
✅ Increase in first-time-right implementations  
✅ Fewer lesson-violating mistakes  
✅ Higher user confidence in agent output quality

---

## Summary

The Quality Gates are your **pre-flight checklist** before coding:

1. **Think** (sequential-thinking)
2. **Research** (perplexity-ask if needed)
3. **Remember** (scan lessons)
4. **Confirm** (get user approval)

All four gates must pass. No exceptions. No shortcuts.

**Why**: Because speed without quality is just expensive rework.
