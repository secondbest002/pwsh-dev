---
priority: high
description: Engineering Standard - Lab-First Development
---

# Protocol 30: Lab-First Development

## 1. Isolation
- Never test complex logic changes directly on production code.
- Always create a `Tests/Lab/` reproduction script or Pester test.

## 2. The Loop
1. Reproduction: Create failing test case.
2. Experimentation: Implement fix/feature in isolation.
3. Verification: Confirm fix in Lab.
4. Integration: Move proven logic into core codebase.

## 3. Cleanliness
- Labs are temporary; lessons extracted are permanent.
- Document successful tests in `.agent/lessons`.
