# PowerShell Coding Standards

## 1. Naming Conventions
- **Functions**: Must use strict `Verb-Noun` format (Get-Verb).
- **Variables**: PascalCase for parameters (`$MyParameter`), camelCase for internal (`$myVariable`).
- **Constants**: UPPER_CASE (`$MAX_RETRIES`).

## 2. Structure & Complexity
- **Modules**: One function per file. Public/Private folder structure.
- **Complexity**: Cyclomatic complexity should be under 15.
- **Output**:
    - Do NOT use `Write-Host` (use `Write-Verbose`, `Write-Warning`).
    - Return objects, not text (unless it's a formatting cmdlet).

## 3. Formatting
- **Indentation**: 4 spaces (no tabs).
- **Braces**: OTBS (One True Brace Style) - Open brace on the same line.
- **Aliases**: Avoid aliases in scripts (`dir` -> `Get-ChildItem`).

## 4. Documentation
- All exported functions MUST have Comment-Based Help.
- `.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`.
