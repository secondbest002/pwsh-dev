---
description: Apply standard formatting, expand aliases, and enforce Serene Design across the entire Module.
---
# Workflow: Universal Tune-Up (The Mechanic) 🔧

**Goal:** Clean, format, and standardize the codebase.
**Iconography:** 󰒓 (Cleanup), 󰄬 (Standard)

## Steps

### 1. Cleanup
- **Turbo**: // turbo Expand-Aliases and enforce PascalCase.
- **BOM**: Ensure UTF8BOM encoding for all files.

### 2. Standardization
- Apply consistent indentation (4 spaces).
- Remove trailing whitespace.

### 3. Metadata Pass
- Update Comment-Based Help versions and dates.

### 4. Verification
- Run `Invoke-ScriptAnalyzer`.
