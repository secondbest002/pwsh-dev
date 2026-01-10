# EmptyX.AgentSDK - Project SOUL PowerShell Wrapper Documentation

> **Version**: 4.0.0  
> **Type**: AI Agent Intelligence Layer  
> **Dependencies**: Python 3.7+, AgentSDK.py

---

## 📋 Overview

EmptyX.AgentSDK is the **PowerShell wrapper for Project SOUL**, providing session tracking, MCP usage logging, lesson intelligence, quality gates, and governance policy enforcement for AI agent interactions.

---

## 🎯 Core Features

### 1️⃣ **Session Management**
- `Start-AgentSession` - Start new session with model tracking
- `Get-AgentSession` - Get current session state
- `Test-AgentSession` - Check if session is active
- `Update-AgentSession` - Update session metadata
- `Stop-AgentSession` - End current session

### 2️⃣ **MCP Usage Tracking**
- `Add-MCPUsage` - Log MCP tool usage (sequential-thinking, perplexity-ask)
- `Get-SessionStats` - Get session statistics

### 3️⃣ **Lesson Intelligence**
- `Update-LessonIndex` - Rebuild lesson index
- `Search-Lessons` - Search lessons by keyword
- `Get-RelevantLessons` - Find lessons relevant to context
- `Find-LessonByTag` - Search lessons by tags

### 4️⃣ **Quality Tracking**
- `Add-TaskLog` - Log task completion
- `Add-ConfidenceScore` - Log confidence scores
- `Test-QualityGates` - Verify quality gate compliance

### 5️⃣ **Governance**
- `Get-AgentPolicy` - Get model-specific governance policy
- `Test-Validators` - Run code validators
- `Get-ContextInjection` - Get dynamic context rules

---

## 📊 Terminal Command Examples

### Session Management
```powershell
# Start session
$session = Start-AgentSession -Model "gemini-2.0-flash-exp"

# Output:
# success: True
# session:
#   session_id: 20260109-002
#   started_at: 2026-01-09 05:22:34 AM
#   model: gemini-2.0-flash-exp
#   tier: moderate-strict

# Get current session
Get-AgentSession

# Check if active
if (Test-AgentSession) {
    Write-Host "Session active"
}

# Update session
Update-AgentSession -Notes "Working on EXVS documentation"

# End session
Stop-AgentSession
```

### MCP Usage Tracking
```powershell
# Log sequential-thinking usage
Add-MCPUsage -Tool "sequential-thinking" -Thoughts 8

# Log perplexity-ask usage
Add-MCPUsage -Tool "perplexity-ask" -Query "EXVS engine features"

# Get session stats
Get-SessionStats

# Output:
# session_id: 20260109-002
# mcp_usage:
#   sequential-thinking: 3 (avg 7.3 thoughts)
#   perplexity-ask: 2
# quality_gates:
#   thought_check: PASS
#   research_check: PASS
```

### Lesson Intelligence
```powershell
# Update lesson index
Update-LessonIndex

# Search lessons
Search-Lessons -Query "Write-Host" -Limit 5

# Get relevant lessons for current task
Get-RelevantLessons -Query "EXVS engine terminal output" -Limit 3

# Output:
# relevant_count: 3
# lessons:
#   - id: 002
#     title: The "Write-Host" Trap
#     relevance: 0.95
#   - id: 004
#     title: NerdFont Standard
#     relevance: 0.87
#   - id: 012
#     title: Headless UI Safety
#     relevance: 0.82

# Find by tags
Find-LessonByTag -Tags @("ui", "safety") -Limit 10
```

### Quality Gates
```powershell
# Log task completion
Add-TaskLog -Name "Create EXVS documentation" -Complexity 6 -DurationMin 45

# Log confidence score
Add-ConfidenceScore -Score 85 -Justification "Comprehensive research completed"

# Test quality gates
Test-QualityGates

# Output:
# ✅ Thought Check: PASS (8 thoughts, threshold: 5)
# ✅ Research Check: PASS (2 searches)
# ✅ Lesson Check: PASS (3 lessons cited)
# ✅ Plan Approval: PASS (user approved)
```

### Governance Policy
```powershell
# Get policy for current model
$policy = Get-AgentPolicy -AsObject

# Output:
# model: gemini-2.0-flash-exp
# strictness_tier: moderate-strict
# enforcement_level: medium
# validators:
#   mandatory: [VerbNoun]
#   recommended: [EXVS, ErrorHandling]
# behavioral_notes:
#   - Apply moderate enforcement
#   - Require sequential-thinking (min 5 thoughts)

# Test validators
Test-Validators -Code $myCode -Module "EmptyX.Theme"

# Get context injection
Get-ContextInjection -Task "scaffold" -Module "EmptyX.Core"
```

---

## 🏗️ Architecture

```
EmptyX.AgentSDK
├── EmptyX.AgentSDK.psm1    # PowerShell wrapper
└── Python Backend:
    ├── AgentSDK.py         # Main CLI
    ├── session.py          # Session management
    ├── mcp_tracker.py      # MCP usage tracking
    ├── lesson_index.py     # Lesson intelligence
    ├── quality_gates.py    # Quality verification
    ├── governance.py       # Policy enforcement
    └── validators.py       # Code validators
```

---

## 🔧 Configuration

The SDK stores data in `.agent/sdk/`:
```
.agent/sdk/
├── sessions/
│   └── 20260109-002.json   # Session data
├── lesson_index.json       # Cached lesson index
├── mcp_usage.json          # MCP tool usage logs
└── quality_metrics.json    # Quality gate metrics
```

---

## 📝 Features in Detail

### Session Tracking
Tracks every AI agent session:
- **Session ID**: Unique identifier (YYYYMMDD-NNN)
- **Model**: Which AI model was used
- **Tier**: Strictness tier (ultra/moderate/guided)
- **Duration**: Session start/end times
- **MCP Usage**: Tools used during session
- **Quality Metrics**: Confidence scores, task logs

### MCP Usage Logging
Tracks MCP tool usage:
- **sequential-thinking**: Number of thoughts
- **perplexity-ask**: Search queries
- **Duration**: Time spent in each tool
- **Compliance**: Tier-specific thresholds

### Lesson Intelligence
Vector search and relevance ranking:
- **Keyword Matching**: TF-IDF scoring
- **Tag-Based**: Search by lesson tags
- **Relevance Ranking**: Most relevant lessons first
- **Context-Aware**: Considers current task/module

### Quality Gates
Enforces quality standards:
- **Thought Check**: Minimum thoughts required
- **Research Check**: External research required
- **Lesson Check**: Relevant lessons cited
- **Plan Approval**: User approval before execution

### Governance System
Three-tier enforcement:
- **SOFT**: Aspirational guidance (.agent/rules/)
- **DYNAMIC**: Context injection (task/module-aware)
- **HARD**: Runtime validators (VerbNoun, EXVS, ErrorHandling)

---

## 🚀 Quick Start

```powershell
# Import module
Import-Module EmptyX.AgentSDK

# Start session
Start-AgentSession -Model "gemini-2.0-flash-exp"

# Log MCP usage
Add-MCPUsage -Tool "sequential-thinking" -Thoughts 8

# Get relevant lessons
Get-RelevantLessons -Query "current task" -Limit 3

# Test quality gates
Test-QualityGates

# End session
Stop-AgentSession
```

---

## 🎯 Integration with Workflows

Used in `/engage-protocols` workflow:
```powershell
# Session initialization
$session = Start-AgentSession -Model "[detected]"

# Get relevant lessons
$relevant = Get-RelevantLessons -Query "[last session focus]" -Limit 3

# Test quality gates
Test-QualityGates

# Get governance policy
$policy = Get-AgentPolicy -AsObject
```

---

## 📊 Quality Gate Thresholds

| Tier | Min Thoughts | Research Required | Lesson Check |
|------|--------------|-------------------|--------------|
| **ultra-strict** | 8+ | Always | Always |
| **moderate-strict** | 5+ | For complex tasks | Always |
| **guided** | 3+ | Optional | Recommended |

---

## 🛡️ Validators

### VerbNoun Validator
Ensures PowerShell functions use approved verbs:
```powershell
# PASS: Get-Instagram, Set-Config
# FAIL: Fetch-Instagram, Configure-Settings
```

### EXVS Validator
Bans `Write-Host` in EmptyX modules:
```powershell
# PASS: Write-SereneLog
# FAIL: Write-Host "message"
```

### ErrorHandling Validator
Requires try/catch for risky operations:
```powershell
# PASS: try { $RawUI.WindowSize } catch {}
# FAIL: $RawUI.WindowSize (crashes in headless)
```

---

**Total Functions**: 20+  
**Python Backend**: AgentSDK.py  
**Data Storage**: `.agent/sdk/`  
**Module Type**: AI Intelligence Layer
