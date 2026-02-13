# Lesson: Serene Reading with Glow Watch Mode

> **ID**: 031-serene-reading-watch-mode
> **Topic**: CLI UX / Documentation
> **Context**: Enhancing the "view" alias (Glow) for real-time interaction.

## 🧐 The Conflict/Need
During active development or documentation updates, users often need to see the rendered output of their `.md` files repeatedly. Manually running `view file.md` after every save creates cognitive friction and breaks the "Serene" flow.

## 💡 The Lesson: Live Reading
Glow features a native "watch" mode (`-w`) that persists the terminal view and re-renders automatically whenever the source file changes.

### 🛠️ Execution
Instead of standard viewing:
```powershell
view README.md
```

Use **Watch Mode**:
```powershell
view -w README.md
```

### 🌟 Why it's "Serene"
- **Low Friction**: Updates appear instantly on save.
- **Deep Focus**: Stay in your TUI environment; no need to switch to a browser or separate previewer.
- **Agent Synergy**: Perfect when working with AI agents that edit files; you see the agent's work appear instantly in beautiful markdown.

## ✅ Implementation Checklist
- [x] Ensure `glow` is aliased to `view` in `$PROFILE`.
- [x] Train muscle memory to prefer `view -w` during documentation drafting.
- [x] Use it to verify `CHANGELOG.md` or `DOCUMENTATION.md` live updates.

---
*Wisdom archived for the EmptyX Ecosystem.*
