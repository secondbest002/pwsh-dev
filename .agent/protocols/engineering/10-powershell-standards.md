---
trigger: always_on
glob:
description: PowerShell Technical Standards - Pester, Architecture, Code Style
---
# PowerShell Technical Standards

## Testing Standards
- **Framework**: **Pester 5** is mandatory.
- **Syntax**: Use It blocks, Mock for dependencies, and Should assertions.
- **Coverage**: Critical paths MUST have integration tests.

### Test Execution Protocol
- **Agent Responsibility**: Generate robust Pester 5 test code/files.
- **User Responsibility**: Execute the tests manually in the terminal.
- **Feedback Loop**: User reports results (paste output); Agent analyzes and iterates.

## Architectural Standards

### Scaffolding
- **Pattern**: Follow the **Enterprise/Serene** scaffolding pattern.
- **Separation**: Distinct separation between Logic (Internal), Public Functions (API), and Private Functions (Helpers).

### Context-Aware Optimization
- **Fit-for-Purpose**: Distinguish between "Enterprise-grade" (robust, compliant) and "Script" (lightweight, single-file) levels of optimization.

## Code Quality & Style

### Naming Conventions
- **Strict Compliance**: All functions must follow Verb-Noun format.
- **Clarity**: Variable names should be descriptive.

### Error Handling
- **No Silent Failures**: Use robust try/catch blocks.
- **Feedback**: Provide meaningful custom error messages to the user.
