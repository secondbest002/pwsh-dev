---
description: Load core principles and quality gates into memory
---
# Workflow: Engage Protocols

Initialize session, load principles, and verify constraints.

## 0. Session Initialization
// turbo-all
1. Check `EmptyX.AgentSDK` availability.
2. If available: `Import-Module EmptyX.AgentSDK -Force; $session = Start-AgentSession -Model "unknown"`
3. If unavailable: Continue without tracking.

## 1. Protocol & Knowledge Base Loading
// turbo-all
1. Read `.agent/brain_manifest.json`.
2. Read `.agent/protocols/governance/` and `.agent/protocols/engineering/`.
3. If SDK: `Get-RelevantLessons -Query "general" -Limit 3`. Else: Read `.agent/lessons/README.md`.

## 2. Session Recall
// turbo-all
1. Read latest `.agent/memories/session_logs/`.
2. Extract context (`@focus`, `@status`, `@decided`, `@pending`).

## 3. Handshake & Governance Check
// turbo-all
1. Affirm Universal Workflows (`/scaffold`, `/debug`, `/audit`, `/test`, `/enhance`, `/learn`).
2. Run `Test-QualityGates` and `.agent/sdk/Get-AgentPolicy.ps1` (if SDK available).

## 4. Status Alignment
Output concisely:
- Session ID: [ID/NA]
- Model/Tier: [Model] / [Tier]
- Target Focus: [Session focus]
- Mandatory Tools: [Thinking/Research status]
