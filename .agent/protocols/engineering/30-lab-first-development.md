---
priority: high
description: Engineering Standard - Lab-First Development
---

# Protocol 30: Lab-First Development 🧪

## 1. Isolation
- Never test complex logic changes directly on the production codebase.
- Always create a `Tests/Lab/` reproduction script or a standalone Pester test.

## 2. The Loop
1. **Reproduction**: Create a failing test case in the Lab.
2. **Experimentation**: Implement the fix/feature in isolation.
3. **Verification**: Confirm the fix works in the Lab.
4. **Integration**: Move the proven logic into the core codebase.

## 3. Cleanliness
- Labs are temporary but their lessons are permanent.
- Successful Lab results should be codified into `.agent/lessons`.
