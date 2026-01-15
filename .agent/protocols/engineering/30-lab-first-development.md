---
trigger: always_on
glob:
description: Engineering Protocol - Lab-First Development Strategy
---
# Lab-First Development 🧪

> "Don't cook in the living room."

## The Rule

All **new feature designs**, **complex refactors**, and **exploratory debugging** MUST begin in the `Lab\` environment.

### 🚫 Forbidden in Production (Modules/)
- Prototyping "half-baked" ideas.
- Writing unstructured scripts to test functionality.
- Modifying core logic without a working isolated proof-of-concept.

### ✅ Mandatory in Lab (Lab/)
- Creating a new subdirectory for the feature (e.g., `Lab/Feature-X`).
- Using `_Init.ps1` to load the latest source code.
- "Messy" coding to find the solution.

## The Workflow

1.  **Trigger**: User has an idea or a bug report.
2.  **Setup**: Agent creates `Lab/Ticket-ID-Description/`.
3.  **Tinker**: Agent writes `poc.ps1` inside that folder.
4.  **Verify**: Agent runs `poc.ps1` using the Lab environment.
5.  **Promote**: Only AFTER success, Agent implements clean code in `Modules/`.

## Why?

- **Safety**: Keeps the `Modules/` folder pristine and deployable at all times.
- **Speed**: Allows rapid iteration without worrying about code quality rules (initially).
- **Isolation**: Prevents side-effects from polluting your main PowerShell session.
