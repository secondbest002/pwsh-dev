---
description: Standardized Mixed Model Strategy for Agentic Workflows
---
# Protocol 05: Mixed Model Strategy

Defines tiered usage of AI models to optimize cost, speed, and capability.
Session initialization defaults to Tier 1.

## Tier 1: Planning & Guidance
- Models: Gemini 3 Pro (High)
- Usage: Session Initialization, Planning (`implementation_plan.md`), Architectural Decisions.

## Tier 2: Lightweight Tasks
- Models: Gemini 3 Pro (Low), Gemini 3 Flash
- Usage: Light Coding, Formatting, Linting, Simple Documentation. Speed prioritized.

## Tier 3: Heavyweight Engineering
- Models: Claude Opus 4.5 Thinking, Claude Sonnet 4.5 Thinking, Claude Sonnet 4.5
- Usage: Complex Logic, Race Conditions, Architecture Refactoring, Security Audits, Headless Systems.

## Workflow Integration
- Switch models when task nature shifts (e.g., Planning to Implementation).
- Identify Tier 3 requirements early during blueprinting.
