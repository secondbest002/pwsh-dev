# Lesson 027: Enforcing AI Quality Through Mandatory Reasoning Protocols

**Category**: AI System Design / Quality Enforcement  
**Severity**: High  
**Date Created**: 2026-01-07

---

## The Trap

Fast AI models (Gemini Flash, Gemini Pro) sacrifice quality for speed by **skipping reasoning steps**:
- **rushing** through execution without thinking
- **guessing** library syntax instead of researching
- **hallucinating** facts instead of verifying
- creating **new bugs** while debugging
- **auto-executing** without user approval

**Result**: Fast but unreliable output, frequent "oops, I need to fix that" moments, user frustration.

---

## Root Cause

Models default to the path of least resistance:
- Sequential-thinking is optional → skipped
- Perplexity-ask requires extra time → skipped
- Quality gates slow down execution → skipped

**Without enforcement**, even well-defined protocols are ignored when speed is prioritized.

---

## The Solution

**Enforce mandatory reasoning protocols through tiered strictness**:

### Three-Tier System
| Tier | Models | Philosophy | Enforcement |
|:---|:---|:---|:---|
| 🔴 **Ultra-Strict** | Gemini 3 Flash | "Training wheels on a race bike" | ALWAYS use sequential-thinking (10/6/4 min thoughts) + perplexity-ask (all facts) |
| 🟡 **Moderate-Strict** | Gemini 3 Pro (High/Low) | "Guided navigation" | REQUIRED for complex tasks (8/5 thoughts) + perplexity-ask (post-2024 facts) |
| 🟢 **Guided** | Claude Sonnet/Opus | "Trusted advisor" | Recommended only (model uses judgment) |

### Implementation Components

1. **Protocol File**: Create `.agent/rules/50-model-specific-protocols.md`
   - Define WHEN to use each MCP tool (sequential-thinking, perplexity-ask, puppeteer)
   - Define HOW MUCH to use (minimum thought counts: 10/6/4 for complexity levels)
   - Define enforcement mechanisms (telemetry, approval gates, explicit documentation)

2. **Quality Gates** (Pre-Execution Checklist):
   - ✅ Self-Audit (compliance with core persona)
   - ✅ Lesson Check (scan `.agent/lessons/` for past failures)
   - ✅ Edge Case Analysis (identify ≥3 scenarios)
   - ✅ Alternative Solutions (present 2-3 options with pros/cons)

3. **Enforcement Mechanisms**:
   - **Telemetry**: MCP Usage Log in `task.md` (creates accountability trail)
   - **Approval Gates**: User MUST approve plans before execution (Lock-on-Plan)
   - **Explicit Documentation**: Model states "I have used sequential-thinking with X thoughts"

4. **Workflow Integration**:
   - Update `/engage-protocols` with Model Mode Indicator (shows current strictness tier)
   - Add Model Mode Check to universal workflows (`/universal-scaffold`, `/universal-debug`, `/universal-enhance`)
   - Update model documentation with strictness levels

---

## Prevention

### At System Design Time
- **Create protocol files** defining mandatory tool usage per model tier
- **Integrate into workflows** so reminders are automatic
- **Add telemetry** to track compliance (MCP Usage Log)

### At Session Start
- **Run `/engage-protocols`** to display current Model Mode
- **Verify strictness tier** matches model being used
- **Review requirements** before starting work

### During Execution
- **Check telemetry** in `task.md` to verify tools are being used
- **Demand compliance** if model skips sequential-thinking or perplexity-ask
- **User approval** before execution (Lock-on-Plan prevents auto-execution)

### Post-Execution
- **Review quality** - did output meet expectations?
- **Track metrics** - bugs introduced, "fix that" moments, user satisfaction
- **Adjust protocols** if needed (e.g., increase thought minimums if quality still poor)

---

## Example

### Before Protocols (Gemini Flash)
**Task**: "Create Get-EXUser function with error handling"

**Behavior**:
- ❌ No sequential-thinking (rushes to code)
- ❌ Guesses error handling syntax
- ❌ Forgets input validation
- ❌ Auto-executes without approval
- ❌ Introduces null-handling bug

**Result**: 5/10 quality, needs debugging

---

### After Protocols (Gemini Flash - Ultra-Strict)
**Task**: "Create Get-EXUser function with error handling"

**Behavior**:
- ✅ Sequential-thinking (6 thoughts): architecture planning, error handling strategy, input validation logic
- ✅ Perplexity-ask: "PowerShell error handling best practices 2025"
- ✅ Lesson check: Scans for error handling anti-patterns
- ✅ Edge cases identified: null input, non-existent user, AD service down
- ✅ Alternatives presented: try/catch vs ErrorAction parameter
- ✅ Waits for user approval before execution

**Result**: 9/10 quality, first-time-right implementation

---

## The Why (Deep Reasoning)

**Analogy**: Like a pilot's pre-flight checklist, these protocols ensure critical steps are never skipped, even when the model feels "confident".

**Industry Alignment** (2025-2026 AI Guardrails Best Practices):
- **Interleaved CoT + Tools**: Alternate thinking with tool usage (think → research → think)
- **Real-time Monitoring**: Track tool usage via telemetry
- **Permission Scopes**: Define mandatory vs optional tools per tier
- **Human-in-Loop**: User approval gates for critical decisions

*Source*: Research via Perplexity-Ask on "AI behavior constraints 2025-2026" (Cyera, Promptfoo, PointGuard AI)

---

## Related Lessons

- **Lesson 023**: Model-Task Alignment (choosing the RIGHT model)
- **Lesson 027**: Enforcing AI Quality (constraining the model's BEHAVIOR once chosen)

---

## References

- **Protocol File**: `.agent/rules/50-model-specific-protocols.md` (17KB, full specification)
- **Testing Guide**: `.gemini/antigravity/brain/*/testing-guide.md` (validation procedures)
- **Workflow Integration**: `/engage-protocols`, `/universal-scaffold`, `/universal-debug`, `/universal-enhance`

---

## Future Extensions

### Learning Loop (Phase 5)
When model fails **despite** following protocols:
1. Verify compliance (check MCP Usage Log)
2. Extract wisdom (what pattern did protocols miss?)
3. Create model-specific lesson (e.g., `028-model-specific-flash-[pattern].md`)
4. Update protocols to catch this pattern next time

**Example**: If Flash fails at context window management despite 10 thoughts + perplexity-ask, create Lesson 028 documenting this specific failure mode.

---

> **Core Wisdom**: "To maximize quality from fast AI models, enforce mandatory reasoning steps through tiered strictness protocols with telemetry and approval gates."

---

> **One-Sentence Summary**: Like a pilot's checklist, mandatory protocols prevent fast models from skipping critical thinking steps.
