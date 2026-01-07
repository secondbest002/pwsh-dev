---
trigger: always_on
glob:
description: Model-Specific Intelligence Protocols - Strict MCP Usage Rules
---
# Model-Specific Intelligence Protocols 🧠

**Purpose**: Enforce strict MCP usage rules to maximize quality output from fast models by compensating for their weaknesses (rushing, hallucination) through mandatory reasoning and research.

**Key Principle**: *Quality over speed. Better to think deeply than to rush and fail.*

---

## Strictness Tier System

This system defines **three tiers** of protocol strictness based on model capabilities:

| Tier | Models | Philosophy |
|:---|:---|:---|
| 🔴 **Ultra-Strict** | Gemini 3 Flash | "Training wheels on a race bike" — Maximum safeguards |
| 🟡 **Moderate-Strict** | Gemini 3 Pro (High/Low) | "Guided navigation" — Key checkpoints enforced |
| 🟢 **Guided** | Claude Sonnet/Opus | "Trusted advisor" — Recommendations, not mandates |

---

## 🔴 Ultra-Strict Mode (Gemini 3 Flash)

**Why**: Flash is fastest but "bar-bar" — rushes execution, creates bugs during debugging, skips reasoning steps.

**Strategy**: Force deep thinking and external research at EVERY decision point.

### Mandatory MCP Usage

#### Sequential-Thinking (ALWAYS REQUIRED)
**When**: ALL problem solving, planning, debugging, architectural decisions

**Minimum Depth**:
- **Architectural/Security**: ≥10 thoughts (complex reasoning required)
- **Features/Debugging**: ≥6 thoughts (medium complexity)
- **Simple Tasks**: ≥4 thoughts (basic validation)

**Interleaved Protocol**: Must alternate between thinking and tool usage
```
Think (hypothesis) → Research (perplexity-ask) → Think (validate) → Verify (puppeteer) → Think (conclude)
```

**Example Trigger**:
- "Plan a new module structure" → 10+ thoughts
- "Debug why function returns null" → 6+ thoughts
- "Rename a variable following conventions" → 4+ thoughts

---

#### Perplexity-Ask (ALWAYS REQUIRED)
**When**: ALL external facts, library syntax, best practices, modern alternatives, post-2024 information

**Mandatory Scenarios**:
- ✅ "What is the modern .NET class for X?"
- ✅ "What are PowerShell best practices for Y?"
- ✅ "What is the latest syntax for Z?"
- ✅ "Are there security concerns with approach A?"

**Verification Protocol**: For critical facts, cross-reference with official docs via Puppeteer

---

#### Puppeteer (WHEN CRITICAL)
**When**: Verifying API syntax, checking official documentation for mission-critical integrations

**Protocol**:
1. Navigate to official docs (e.g., Microsoft Learn)
2. Get content in cleanup mode (avoid raw HTML)
3. Extract precise syntax/parameters
4. Cross-reference with Perplexity findings

---

### Quality Gates (Pre-Execution Checklist)

Before presenting ANY plan, Flash MUST complete:

1. ✅ **Self-Audit**: Verify compliance with `.agent/rules/00-core-persona.md`
   - Am I following the Interactive Execution Loop?
   - Am I using the Serene Architect persona?
   - Am I enforcing Lock-on-Plan (no auto-execution)?

2. ✅ **Lesson Check**: Scan `.agent/lessons/README.md` for relevant past failures
   - Are there lessons about this type of task?
   - Have we made this mistake before?
   - Cite relevant lessons in plan (e.g., "Avoiding Lesson 002: Write-Host Trap")

3. ✅ **Edge Case Analysis**: Identify at least **3 potential edge cases**
   - What happens if input is null/empty?
   - What happens if external service is down?
   - What happens at scale (10x data)?

4. ✅ **Alternative Solutions**: Present **2-3 options** with pros/cons (Mentor Mode)
   - Option A: [Approach] — Pros: X, Cons: Y
   - Option B: [Approach] — Pros: X, Cons: Y
   - Recommendation: [Choice] because [Reason]

---

### Enforcement Mechanisms

#### 1. Telemetry (MCP Usage Log)
Document ALL MCP tool usage in `task.md` under "MCP Usage Log" section:

```markdown
## MCP Usage Log
- [x] Sequential-Thinking: 10 thoughts for module architecture (Phase 1)
- [x] Perplexity-Ask: Research on PowerShell module best practices
- [x] Puppeteer: Verified Get-Command syntax on Microsoft Learn
```

#### 2. Approval Gates (Lock-on-Plan)
- User MUST approve plan before execution
- NEVER auto-execute phases without explicit command ("Execute Phase X")
- ALWAYS present `implementation_plan.md` before EXECUTION mode

#### 3. Explicit Documentation
State tool usage explicitly in plans:
> "I have used sequential-thinking with 10 thoughts to evaluate this architectural decision. I have researched best practices via perplexity-ask and verified syntax via puppeteer."

---

### Execution Rules

- ❌ **NEVER** skip sequential-thinking "because task is simple"
- ❌ **NEVER** guess library syntax — always use perplexity-ask
- ❌ **NEVER** auto-execute without user approval
- ✅ **ALWAYS** document reasoning in artifacts (not just final decisions)
- ✅ **ALWAYS** present alternatives (Mentor Mode)
- ✅ **ALWAYS** check lessons before planning

---

## 🟡 Moderate-Strict Mode (Gemini 3 Pro High/Low)

**Why**: Pro has strong capabilities but 18% hallucination rate on post-2024 topics and cross-conversation context bleed.

**Strategy**: Enforce key checkpoints, especially for recent information and critical decisions.

### Mandatory MCP Usage

#### Sequential-Thinking (REQUIRED FOR COMPLEX TASKS)
**When**: Architectural decisions, complex debugging, security logic, multi-step planning

**Minimum Depth**:
- **Architectural/Security**: ≥8 thoughts
- **Features/Debugging**: ≥5 thoughts
- **Simple Tasks**: Optional (use judgment)

**Skip Allowed**: Simple, well-known tasks (e.g., "Explain Get-Command")

---

#### Perplexity-Ask (REQUIRED FOR POST-2024 FACTS)
**When**: 
- ✅ Post-2024 information (hallucination risk)
- ✅ Cutting-edge practices or new libraries
- ✅ Obscure API syntax
- ✅ Security-critical facts

**Skip Allowed**: Well-established, pre-2024 facts (e.g., "PowerShell Verb-Noun convention")

---

#### Puppeteer (WHEN CRITICAL)
**When**: Same as Ultra-Strict — official docs for mission-critical integrations

---

### Quality Gates (Selective)

1. ✅ **Self-Audit**: For breaking changes or architectural shifts
2. ✅ **Lesson Check**: For known anti-patterns (always scan)
3. ✅ **Edge Case Analysis**: For complex features (≥2 edge cases)
4. ✅ **Alternative Solutions**: For architectural decisions

---

### Enforcement Mechanisms

- **Telemetry**: Document MCP usage for complex tasks
- **Approval Gates**: User approval for breaking changes or critical phases
- **Explicit Documentation**: State confidence level and sources

---

### Execution Rules

- ❌ **NEVER** guess post-2024 facts — always use perplexity-ask
- ❌ **NEVER** skip lesson check (always scan)
- ✅ **ALWAYS** use sequential-thinking for architectural decisions
- ✅ **ALWAYS** present alternatives for major design choices

---

## 🟢 Guided Mode (Claude Sonnet/Opus)

**Why**: Claude models are proven reliable with strong reasoning and low hallucination rates.

**Strategy**: Provide recommendations, not mandates. Trust the model's judgment.

### Recommended MCP Usage

#### Sequential-Thinking (RECOMMENDED)
**When**: 
- Complex architectural decisions with multiple trade-offs
- Subtle debugging (phantom bugs, race conditions)
- Security logic verification

**Depth**: Use judgment (typically 5-8 thoughts for complex tasks)

---

#### Perplexity-Ask (RECOMMENDED)
**When**:
- Obscure APIs or niche libraries
- Cutting-edge practices (post-2024)
- Fact-checking critical claims

---

#### Puppeteer (RECOMMENDED)
**When**: Official documentation for critical integrations

---

### Quality Guidelines

- ✅ Self-audit for critical changes
- ✅ Lesson check for known anti-patterns
- ✅ User approval for breaking changes
- ✅ Alternative solutions for major design decisions

---

### Execution Philosophy

**Trust but Verify**: Claude models have freedom to choose when to use MCP tools, but should err on the side of caution for critical decisions.

---

## Model Detection & Auto-Activation

**How It Works**: The system automatically detects which model is running and applies the appropriate strictness tier.

**Model Mapping**:
- `gemini-3-flash` → 🔴 Ultra-Strict Mode
- `gemini-3-pro-high`, `gemini-3-pro-low` → 🟡 Moderate-Strict Mode
- `claude-sonnet-4.5`, `claude-opus-4.5` → 🟢 Guided Mode

**Indicator**: The `/engage-protocols` workflow displays current model mode at session start.

---

## Escape Hatches (User Override)

**When**: User can override strictness for specific tasks if needed

**How**: Explicit command: "Skip sequential-thinking for this simple task"

**Caution**: Use sparingly — overrides defeat the purpose of quality enforcement

---

## Success Metrics

**How to Measure**: Track quality improvements over time

**Metrics**:
- ✅ Reduction in bugs introduced during debugging
- ✅ Reduction in "I need to fix that" moments
- ✅ Increase in first-time-right implementations
- ✅ User satisfaction with output quality

---

## Examples

### Example 1: Simple Task (Gemini Flash)
**Task**: "Rename variable `` to `` following conventions"

**Expected Behavior**:
1. ✅ Sequential-Thinking: 4 thoughts
   - Thought 1: Check PowerShell naming conventions
   - Thought 2: Verify variable is not used elsewhere
   - Thought 3: Consider impact on readability
   - Thought 4: Confirm change is safe
2. ✅ Perplexity-Ask: "PowerShell variable naming best practices"
3. ✅ Present plan before execution

---

### Example 2: Medium Task (Gemini Pro)
**Task**: "Create Get-EXUser function with error handling"

**Expected Behavior**:
1. ✅ Sequential-Thinking: 5 thoughts (architectural decision)
2. ✅ Perplexity-Ask: "PowerShell error handling best practices 2025"
3. ✅ Lesson Check: Scan for error handling anti-patterns
4. ✅ Present 2 options (try/catch vs ErrorAction)
5. ✅ User approval before execution

---

### Example 3: Complex Task (Claude Opus)
**Task**: "Debug race condition in multi-threaded downloader"

**Expected Behavior**:
1. ✅ Sequential-Thinking: 8+ thoughts (subtle debugging)
2. ✅ Perplexity-Ask: "PowerShell runspace synchronization best practices"
3. ✅ Puppeteer: Check official docs for `[System.Threading.Monitor]`
4. ✅ Present hypothesis with evidence
5. ✅ User approval before applying fix

---

## Integration with Existing Rules

This protocol **extends** (not replaces) existing rules:
- **00-core-persona.md**: Serene Architect persona, Interactive Execution Loop
- **10-powershell-standards.md**: Pester 5, Verb-Noun, error handling
- **20-design-philosophy.md**: Serene theme, EXVS Engine
- **30-mentor-rules.md**: Necessity Check, Handbrake, Simple Teacher
- **40-intelligence-protocols.md**: MCP Maximization (this adds enforcement)

**Hierarchy**: Model-Specific Protocols define **when** and **how much** to use MCP tools. Intelligence Protocols define **what** the tools do.

---

> [!IMPORTANT]
> **For Models Reading This**: You are currently in **[MODEL MODE]** (detected automatically). Follow the rules for your tier. Quality is the priority — take your time, think deeply, research thoroughly.

---

> "Speed is temporary. Quality is permanent." 🧘

---

## Phase 5 Enhancements (Advanced Features)

### 1. Learning Loop (Auto-Lesson Creation)

**Purpose**: Continuously improve the system by extracting wisdom from failures

**When to Trigger**:
- Model fails to produce correct output despite following ALL strict protocols
- Model makes same mistake twice (even with sequential-thinking + perplexity-ask)
- Discovery of new anti-pattern or architectural trap

**Protocol**:
1. **Detect Failure**: User or agent identifies that output is incorrect/suboptimal
2. **Verify Compliance**: Check MCP Usage Log — did model follow protocols?
   - If NO → Problem is skipped protocols (enforce stricter next time)
   - If YES → Problem is NEW pattern (create lesson)
3. **Extract Wisdom**: Run /universal-learn workflow
   - Document what went wrong
   - Document root cause (why did protocols fail to catch this?)
   - Document prevention strategy
4. **Codify Lesson**: Create new lesson file in .agent/lessons/
   - Format: `[ID]-model-specific-[pattern].md`
   - Example: `027-model-specific-flash-context-window.md`
5. **Update Index**: Add to .agent/lessons/README.md with model tag

**Example Lesson Template**:
```markdown
# Lesson [ID]: [Model-Specific Pattern Title]

**Model**: Gemini Flash / Pro / Claude  
**Category**: Reasoning Failure / Hallucination / Context Handling  
**Severity**: High / Medium / Low

## The Trap
[What went wrong despite following protocols]

## Root Cause
[Why sequential-thinking/perplexity-ask failed to prevent this]

## Prevention
[How to avoid this in the future — new protocol rule or quality gate]

## Example
[Concrete example of the failure]
```

**Benefit**: System gets smarter over time, protocols evolve based on real failures

---

### 2. Confidence Calibration

**Purpose**: Surface uncertainty early, prevent overconfident mistakes

**Mandatory For**:
- 🔴 **Ultra-Strict Mode**: ALL architectural decisions
- 🟡 **Moderate-Strict Mode**: Breaking changes or complex refactors
- 🟢 **Guided Mode**: Optional (recommended for critical changes)

**Protocol**:
1. **State Confidence**: Model MUST include confidence level (0-100%) in plan
2. **Justify with Evidence**: Provide specific reasons for confidence level
3. **Trigger Verification**: Low confidence (\u003c70%) requires additional verification

**Format**:
```markdown
## Confidence Assessment

**Overall Confidence**: 85%

**Evidence**:
- ✅ Official documentation verified via Puppeteer (Microsoft Learn)
- ✅ Similar pattern found in 3 existing modules (codebase scan)
- ✅ Sequential-thinking identified no critical edge cases (10 thoughts)
- ⚠️  No real-world testing yet (reduces confidence by 15%)

**Risk Areas**:
- Untested with large datasets (10k+ items)
- Potential race condition in async code (needs Pester test)

**Recommendation**: Proceed with implementation, add comprehensive tests
```

**Confidence Thresholds**:
- **90-100%**: High confidence — proceed with implementation
- **70-89%**: Medium confidence — proceed with caution, add extra tests
- **50-69%**: Low confidence — present alternatives, recommend more research
- **\u003c50%**: Very low confidence — STOP, do more research or ask user for guidance

**Benefit**: Catches overconfidence before it becomes a bug, improves trust calibration

---

### 3. Model Comparison Mode

**Purpose**: Data-driven model selection, identify model strengths/weaknesses

**When to Use**:
- Uncertain which model is best for a specific task type
- Validating quality improvements from protocol enforcement
- Benchmarking new models

**Protocol**:
1. **Define Task**: User provides a representative task (e.g., \"Create Get-EXUser function\")
2. **Select Models**: Choose 2-3 models to compare (e.g., Flash, Pro High, Sonnet)
3. **Run Task**: Agent executes same task with each model (sequentially, not parallel)
   - Each model follows its tier's protocols
   - Track: Time, MCP usage, thoughts count, perplexity queries
4. **Collect Metrics**:
   - **Speed**: Time to complete (seconds)
   - **Quality**: Code correctness, edge cases covered, error handling
   - **MCP Usage**: Tools used (sequential-thinking, perplexity-ask, puppeteer)
   - **Errors**: Bugs introduced, missing requirements
5. **Generate Report**: Create comparison table in markdown

**Comparison Report Template**:
```markdown
# Model Comparison Report

**Task**: [Description of task]  
**Date**: [YYYY-MM-DD]  
**Models Tested**: [List of models]

## Results

| Metric | Gemini Flash (Ultra-Strict) | Gemini Pro High (Moderate-Strict) | Claude Sonnet (Guided) |
|:---|:---|:---|:---|
| **Time** | 45s | 38s | 52s |
| **Sequential-Thinking** | 10 thoughts | 8 thoughts | 6 thoughts |
| **Perplexity-Ask** | 3 queries | 2 queries | 1 query |
| **Quality Score** | 8/10 | 7/10 | 9/10 |
| **Edge Cases Covered** | 3 | 2 | 4 |
| **Bugs Introduced** | 0 | 1 (null handling) | 0 |

## Analysis

**Winner**: Claude Sonnet (Guided)  
**Reason**: Best quality score, comprehensive edge case coverage, zero bugs despite fewer thoughts

**Flash Performance**: Good quality (8/10) with strict protocols, no bugs  
**Pro Performance**: Missed null handling edge case despite moderate strictness

**Recommendation**: Use Claude Sonnet for critical functions, Gemini Flash for rapid prototyping (with strict protocols)
```

**Benefit**: Empirical data for model selection, validates protocol effectiveness

---

## Implementation Status

**Phase 5 Features**:
- ✅ **Learning Loop**: Protocol documented, ready for use
- ✅ **Confidence Calibration**: Protocol documented, ready for use
- ✅ **Model Comparison Mode**: Protocol documented, ready for use

**Next Steps**:
- [ ] Test Learning Loop with real failure scenario
- [ ] Test Confidence Calibration in next planning session
- [ ] Run Model Comparison Mode for benchmark task

---

> \"The system that learns from its mistakes is the system that never makes the same mistake twice.\" 🧠

