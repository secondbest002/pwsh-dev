# 📚 The Holy Book of Awareness (Knowledge Base)

> "Those who cannot remember the bugs of the past are condemned to repeat them."

This directory contains the collective wisdom of the EmptyX development journey. The Agent MUST consult this index before starting any critical infrastructure work.

## 📖 The Commandments

| ID | Title | Core Lesson |
| :--- | :--- | :--- |
| **001** | [The Scope Bug](./001-powershell-scoping.md) | `.` source in Functions = 💀. Use Discovery-Then-Load. |
| **002** | [ The Write-Host Trap](./002-write-host-trap.md) | `Write-Host` is banned. Use `Write-SereneLog`. |
| **003** | [The Monolith](./003-monolith-architecture.md) | Split UI and Logic. Max 200 lines/file. |
| **004** | [NerdFonts Standard](./004-nerdfont-standard.md) | No Emojis. Use `Get-EXGlyph` for consistency. |
| **005** | [Serene Safety](./005-automation-safety.md) | "Speed Kills". Always throttle loops > 10 items. |
| **006** | [Browser-First Harvest](./006-browser-first-harvest.md) | Use user's browser for discovery, backend for downloading. |
| **007** | [Static Array Trap](./007-static-array-trap.md) | `@()` + `.Add()` / `AddRange` = 💀. Use `[List[T]]` + cast. |
| **008** | [The Export Override](./008-export-module-member-trap.md) | `Export-ModuleMember` in code kills Manifest exports. |
| **011** | [PSSA Suppression Blindness](./011-pssa-suppression-blindness.md) | `[Diagnostics.CodeAnalysis.SuppressMessageAttribute]` |
| **012** | [Headless UI Safety](./012-headless-ui-safety.md) | `try { $RowUI... } catch {}` |
| **013** | [Internal Testing Strategy](./013-internal-testing-strategy.md) | `. "$PSScriptRoot\..\Internal\File.ps1"` |
| **014** | [The Headless RawUI Trap](./014-headless-rawui-crash.md) | Wrap `$RawUI` in `try/catch` for CI/Pester safety. |
| **015** | [Ghost Protocol Safety](./015-ghost-protocol-safety.md) | Use Gaussian Jitter & Coffee Breaks, never static sleep. |
| **016** | [Smart Probe Pattern](./016-smart-probe-pattern.md) | Using lightweight probes to handle ambiguous user input. |
| **017** | [Start-Process Quoting](./017-start-process-argument-quoting.md) | Strings with spaces in `-ArgumentList` need explicit quotes. |
| **018** | [CLI Wrapper Fragility Pattern](./018-cli-wrapper-fragility.md) | External CLI tools can change their API without warning; validate and fallback. |
| **019** | [Provisioning Recipe](./019-provisioning-recipe.md) | Automate environment setup (Scoop/Winget) via `Bootstrap.ps1`. |
| **020** | [Workspace Garage Trap](./020-workspace-garage-trap.md) | Always `cd` to project root before Git operations. |
| **021** | [Secret Air-Gap](./021-secret-air-gap.md) | Store API Keys/Cookies outside the Git-synced workspace. |
| **022** | [Scoop Admin Trap](./022-scoop-admin-trap.md) | Scoop refuses install as Administrator — by design. |
| **023** | [Model-Task Alignment](./023-model-task-alignment.md) | Match model tier to task criticality. See `.agent/models/`. |
| **024** | [Ethical API Integration](./024-ethical-api-integration.md) | Cache + Respect rate limits. Never circumvent with IP rotation. |
| **025** | [Ghost Buffer Mining](./025-ghost-buffer-mining.md) | Mine existing command history instead of building new tracking. |
| **026** | [SuppressMessageAttribute Placement](./026-suppress-message-attribute-placement.md) | Attributes go INSIDE function, on `param()` block. |
| **027** | [AI Quality Enforcement](./027-ai-quality-enforcement.md) | Enforce mandatory reasoning via tiered strictness (deprecated - see 028). |
| **028** | [Principle Over Prescription](./028-principle-over-prescription.md) | Universal principles > model-specific rules. Adapt to task, not model. |
| **029** | [The Memory Anchor Pattern](./029-memory-anchor.md) | Structured state (`memory.json`) > Volatile Chat Context. |
| **030** | [The Transparency Gate](./030-transparency-gate.md) | Explain Git markers (D/U/M) to users during heavy refactors. |
| **031** | [Subprocess IO Encoding](./031-subprocess-io-encoding.md) | Set `PYTHONIOENCODING=utf-8` for Unicode in Python subprocesses. |
| **032** | [Range Operator Character Split](./032-range-operator-character-split.md) | PowerShell `[x..y]` on single string returns chars, not elements. |
| **033** | [EXVS Stdout Pollution](./033-exvs-stdout-pollution.md) | Pipe EXVS visuals to `Out-Null` inside functions that return values. |


## 🛠️ Usage
- **Before Scaffolding**: Check for architectural anti-patterns.
- **Before Enhancing**: Check for UI pattern violations.
- **During Review**: Verify code against these laws.
- [004-pester-3-compatibility.md](./004-pester-3-compatibility.md): Testing Modules in Legacy Environments
