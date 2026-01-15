---
description: Create new modules or functions with Cortex Architecture check.
---
# Workflow: Universal Scaffold (The Architect) 🏗️

**Goal:** Rapidly scaffold structure from a single function to a full enterprise module.
**Iconography:** 󰏗 (New), 🧠 (Cortex), 󰊊 (Module)

## Steps

### 1. Scope Analysis (Cortex)
- **Auto-Pilot**: Execute `Get-AutoContext -Task "Scaffold [Name]"` to load context.
- **Tool Protocol**: Execute `EmptyX-Cognition`:
    1.  `structure_problem`:
        - **Goal**: "Scaffold new component [Name]"
        - **Constraints**: ["Enterprise Standard", "Pester 5 Tests"]
    2.  `commit_strategy`: Define if this is a **Module** or **Feature**.

### 2. Knowledge Alignment
// turbo
- **Read Lessons**: Ingest `.agent/lessons/`.
- **Enforce**: 
    - No `Write-Host`.
    - No dot-sourcing in helper scopes.
    - Strict Verb-Noun.

### 3. Generation (Turbo)
// turbo-all
- **For Modules**: Create `Public/`, `Private/`, `Tests/`, `Module.psm1`, `Module.psd1`.
- **For Features**: Generate the function with `[CmdletBinding()]` and `Write-SereneLog`.

### 4. Manifest & Export
- Automatically update `.psd1`.
- Verify `FunctionsToExport`.

### 5. Verification
- **Import**: `Import-Module -Force`.
- **Lint**: `Invoke-ScriptAnalyzer`.
- **Governance**: `Test-Governance -Path [File]`.
- **Visuals**: Show "Scaffolded" success panel.
