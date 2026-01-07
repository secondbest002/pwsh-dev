---
description: Plan and implement new features or enhancements.
---
# Workflow: Universal Enhance (The Forge) 󰐕

**Goal:** Add new capabilities while maintaining architectural integrity and leveraging full agent intelligence.
**Iconography:** 󰐕 (New), 󰒓 (Enhance), 🧠 (Reasoning)

## Steps

### 0. Model Mode Check
// turbo
- **Check Model Tier**: Enhancement requires research and architecture planning. Follow **Model-Specific Protocols** (`.agent/rules/50-model-specific-protocols.md`):
  - 🔴 **Ultra-Strict** (Flash): MANDATORY `sequential-thinking` (min 10 thoughts for architecture) + `perplexity-ask` for modern best practices
  - 🟡 **Moderate-Strict** (Pro): MANDATORY `perplexity-ask` for post-2024 practices
  - 🟢 **Guided** (Claude): Recommended for complex enhancements

### 1. Discovery & Research (The Foundation)
- **Lesson Check**: Scan `.agent/lessons` for relevant past failures.
    - *Action*: Identify constraints (e.g., "No custom hosts per Lesson 002").
- **MCP Research**:
    - **Concepts**: Use `perplexity-ask` to find "modern best practices".
    - **Docs**: Use `puppeteer` ("Rapid Fetcher") to read specific library documentation.
        - *Rule*: DO NOT guess syntax. Fetch the official docs.
        - *Example*: "Fetch https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/invoke-restmethod"

### 2. Design Phase (The Blueprint)
- **Deep Reasoning**: Trigger `sequential-thinking` to plan the architecture.
    - *Goal*: Anticipate edge cases, error handling strategies, and integration points.
    - *Output*: A robust hypothesis or logic flow.
- **Draft Plan**: Create/Update `implementation_plan.md`.
    - Logic/UI Separation: Ensure backend logic is decoupled from `Write-Host`.
    - Define Public vs Private integration.

### 3. Implementation (The Build)
- **Scaffold**: Use `universal-scaffold` for new components if needed.
- **Code**: Implement changes following `10-powershell-standards.md`.
    - *Check*: Use `Write-Serene*` wrappers for output (EXVS).

### 4. Verification (The Proof)
- **Test Generation**: Create Pester 5 tests (`universal-test`) for critical paths.
    - *Coverage*: Ensure Happy Path and ERROR handling are tested.
- **Aesthetic Pass**: Run `universal-design` to ensure icons/colors match Serene theme.
- **Manual Verify**: Ask user to run the feature and verify visually.
