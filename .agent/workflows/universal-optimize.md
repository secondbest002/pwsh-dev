---
description: Optimize performance and eliminate technical debt (Architecture & Speed).
---
# Workflow: Universal Optimize (The Tuner) 󱂷

**Goal:** Eliminate bottlenecks and modernize the codebase.
**Iconography:** 󰄪 (Optimize), 󱂷 (Refactor), 󰙅 (Performance)

## Steps

### 1. Audit & Profile
// turbo
- **Scan**: Identify anti-patterns (e.g., `+=` on arrays, nested loops, massive switch statements).
- **Measure**: If possible, time the current execution of the target area.

### 2. High-Performance Research
- **Optimization Search**: Use `perplexity-ask` to find the fastest .NET approach for the specific bottleneck.
    - *Prompt*: "What is the fastest way to process [Data Type] in PowerShell/C#? ArrayList vs Generic List vs Span?"
- **Refactor Planning**: Use `sequential-thinking` to plan the refactor so it doesn't break dependent logic.

### 3. The Serene Refactor
- **Structural Integrity**: Move complex logic to compiled-style private helpers.
- **Modernization**: Use `Generic.List`, `StringBuilder`, or HashTables where appropriate.
- **Style**: Expand all aliases and ensure full parameter naming.

### 4. EXVS Migration
- Convert any remaining "Loud" output to structured EXVS components (tables, dashboards, charts).

### 5. Verification
- Run Pester tests.
- Compare "Before vs After" execution times.
- Verify zero regression in functionality.

### 6. Reporting
- Show a "Gains Report" using `Invoke-EXVS -Mode chart`.
