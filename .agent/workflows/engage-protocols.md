---
description: Realign Agent with Core Principles and Quality Gates
---
# Workflow: Engage Protocols 🛡️

Use this workflow at the start of every session to load core principles, lessons, and quality gates into active memory.

## Steps

### 0. Session Initialization (Project SOUL)
// turbo-all
1. Check if `EmptyX.AgentSDK` module is available: `Get-Module -ListAvailable EmptyX.AgentSDK`
2. If available:
   ```powershell
   Import-Module EmptyX.AgentSDK -Force
   $session = Start-AgentSession -Model "[detected or 'unknown']"
   # Store: $session.session.session_id, $session.session.model, $session.session.tier
   ```
3. If not available: Display warning and continue without session tracking

### 1. Core Protocol Loading
// turbo-all
1. Read `.agent/brain_manifest.json` to identify active protocols and lessons
2. Read all files in `.agent/protocols/governance/` and `.agent/protocols/engineering/`
3. Acknowledge the **Five Pillars**: Serenity, Safety, Wisdom, Collaboration, Quality

### 2. Knowledge Base Review (with Auto-Relevant Lessons)
// turbo-all
1. Read `.agent/lessons/README.md` for total lesson count
2. **If SDK available**: Use intelligent lesson search:
   ```powershell
   # Get lessons relevant to current context
   $relevant = Get-RelevantLessons -Query "[last session focus or 'general']" -Limit 3
   # Display: $relevant.lessons | ForEach { "- Lesson $($_.id): $($_.title)" }
   ```
3. **If SDK unavailable**: Recall top 3 lessons from README manually
4. Note: "31 lessons indexed in knowledge base"

### 3. Session Recall (Context Grounding)
// turbo-all
1. **Check for previous session**: Look for the most recent file in `.agent/memories/session_logs/`
2. **If found**:
   - Read the session checkpoint (S__ block) from the last session log
   - Extract: `@focus`, `@status`, `@decided`, `@pending`
   - Display: "**Last Session Summary**: [focus] - [status]. Decided: [decisions]. Pending: [next steps]."
3. **If not found**: Display "**First Session**: No previous context available."

### 4. Workflow System Handshake
// turbo-all
1. Acknowledge the **Universal Workflow System**:
   - `/universal-scaffold` for new modules/functions
   - `/universal-debug` for root-cause fixes
   - `/universal-audit` for health scoring & compliance
   - `/universal-test` for Pester 5 testing
   - `/universal-enhance` for feature implementation
   - `/universal-learn` for extracting wisdom
2. Commit to **Architectural Integrity** over temporary patches

### 5. Quality Gate Reminder
// turbo-all
1. Display the **Quality Gate Checklist** (tier-specific thresholds):

```
Before ANY code execution, verify:
✅ Thought Check: Used sequential-thinking? (8+/5+/3+ by tier)
✅ Research Check: Verified facts via perplexity-ask? (required for ultra/moderate)
✅ Lesson Check: Scanned lessons and cited relevant ones? (always required)
✅ Plan Approval Check: User approved execution? (if PLANNING mode)
```

2. Remind: "All plans require explicit user approval before execution (Lock-on-Plan)"
3. **If SDK available**: Run `Test-QualityGates` to show current gate status

### 5.5. Governance System Status
// turbo-all
1. **Load current model's governance policy**:
   ```powershell
   # If SDK available:
   . .agent/sdk/Get-AgentPolicy.ps1
   $policy = Get-AgentPolicy -AsObject
   # Display tier and enforcement level
   ```
2. Display **Governance Report**:
   ```
   ═══════════════════════════════════════════════════════════
   GOVERNANCE SYSTEM STATUS (Three-Tier Enforcement)
   ═══════════════════════════════════════════════════════════
   
   📋 SOFT Layer: .agent/rules/*.md loaded (aspirational guidance)
   🔄 DYNAMIC Layer: Context injection ready (task/module-aware rules)
   🔒 HARD Layer: Runtime validators active (VerbNoun, EXVS, ErrorHandling)
   
   🤖 Model: [model name]
   🔴 Tier: [ultra-strict / moderate-strict / guided]
   ⚙️ Enforcement: [maximum / high / low]
   
   Mandatory Tools:
   - sequential-thinking: ✅ (Policy 05: Min 6 thoughts for >3 complexity)
   - perplexity-ask: ✅ (Policy 05: Required for unknown APIs)
   
   Active Validators:
   - Protocol 05: ✅ (Cognitive Standards Enforced)
   - VerbNoun: ✅ (Approved verb enforcement)
   - EXVS: ✅ (No Write-Host in EmptyX modules)
   - ErrorHandling: ✅ (try/catch for risky ops)
   ═══════════════════════════════════════════════════════════
   ```
3. Note behavioral warnings from policy (for Flash/Pro models)

### 6. Status Report
1. Present a markdown "Session Alignment Report"
2. Include:
   - ✅ Protocol Engagement: COMPLETED
   - 🔮 **Session ID**: [from SDK or "N/A"]
   - 🤖 **Current Model**: [from SDK or "unknown"]
   - 📊 **Strictness Tier**: [from SDK] (ultra-strict/moderate-strict/guided)
   - 🔒 **Governance**: SOFT ✅ | DYNAMIC ✅ | HARD ✅
   - 📚 **Lessons Indexed**: 31 in knowledge base
   - 🎯 **Relevant Lessons**: [from Get-RelevantLessons]
   - ⏱️ **Last Session**: [summary if available]
   - 🛡️ **Quality Gates**: [from Test-QualityGates]
3. Ask: "What would you like to work on today?"

---

> [!IMPORTANT]
> This workflow acts as the "hard reset" for Agent awareness.
> Session tracking via Project SOUL enables MCP usage logging, quality gates, and lesson search.
