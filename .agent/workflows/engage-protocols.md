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
   ```
3. If not available: Continue without session tracking.
4. **Mixed Model Strategy**: Acknowledge that the session initializes in **Tier 1 (Planning)**, but execution may require switching to Tier 2 (Flash) or Tier 3 (Claude) as per `.agent/protocols/engineering/model_tiers.md`.

### 1. Core Protocol Loading
// turbo-all
1. Read `.agent/brain_manifest.json`.
2. Read all files in `.agent/protocols/governance/` and `.agent/protocols/engineering/`.

### 2. Knowledge Base Review
// turbo-all
1. Read `.agent/lessons/README.md`.
2. Retrieve relevant lessons by hashtags.

### 3. Session Recall
// turbo-all
1. Check `.agent/memories/session_logs/` for previous session.
2. If found, read `@focus`, `@status`, `@decided`, `@pending`.

### 4. Workflow System Handshake
// turbo-all
1. Acknowledge the Universal Workflow System (`/universal-*`).

### 5. Quality Gate & Governance Check
// turbo-all
1. Review Quality Gates (Thought/Research/Lesson/Plan checks).
2. If SDK available, run `Test-QualityGates`.
3. Load Governance Policy if available.

### 6. Status Report
1. Present a concise summary:
   - Session ID: [ID]
   - Model: [Model]
   - Tier: [Tier]
   - Lessons Indexed: [Count]
   - Quality Gates: [Status]
2. Ask: "What is the task?"

