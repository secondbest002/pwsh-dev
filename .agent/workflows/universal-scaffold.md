---
description: Create new modules or functions with Serene/Enterprise standards.
---
# Workflow: Universal Scaffold (The Builder) 🏗️

**Goal:** Rapidly scaffold structure from a single function to a full enterprise module.
**Iconography:** 󰏗 (New), 󰅩 (Source), 󰊊 (Module)

## Steps

### 1. Scope Definition
- **Identify Target**: Is this a **New Module** or a **New Feature/Function**?
    - **Module**: Full directory structure, manifest, and loader.
    - **Feature**: Individual script file in `Public/` or `Private/`.

### 2. Model Mode Check
// turbo
- **Check Model Tier**: If using Gemini Flash/Pro, remember **Model-Specific Protocols** (see `.agent/rules/50-model-specific-protocols.md`):
  - 🔴 **Ultra-Strict** (Flash): Use `sequential-thinking` (min 10/6/4 thoughts) + `perplexity-ask` for all external facts
  - 🟡 **Moderate-Strict** (Pro): Use `perplexity-ask` for post-2024 facts + `sequential-thinking` for architectural decisions
  - 🟢 **Guided** (Claude): Recommended only

### 3. Knowledge Alignment
// turbo
- **Read Lessons**: Ingest all lessons from `.agent/lessons/`.
- **Enforce**: 
    - No `Write-Host`.
    - No dot-sourcing in helper function scopes.
    - Strict Verb-Noun naming.

### 3. Generation (Turbo)
// turbo-all
- **For Modules**: Create `Public/`, `Private/`, `Tests/`, `Module.psm1`, `Module.psd1`.
- **For Features**: Generate the function with full Comment-Based Help, CmdletBinding, and `try/catch`.
- **Logic Split**: Always separate UI logic (`Invoke-EXVS`) from core processing logic.

### 4. Manifest & Export
- Automatically update the `.psd1` manifest if a new public function is created.
- Ensure `FunctionsToExport` is an explicit list.

### 5. Verification
- **Import Check**: Run `Import-Module -Force`.
- **Linting**: Run `Invoke-ScriptAnalyzer`. Must be 0 Errors/Warnings.
- **Visuals**: Show a "Scaffolded" success panel via EXVS.
