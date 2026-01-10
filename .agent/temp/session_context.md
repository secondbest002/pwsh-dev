# Session Context: TikTok Downloader Debug & Visual Refresh

> **Session ID**: 20260110-002
> **Date**: 2026-01-10
> **Duration**: ~1 hour
> **Model**: Claude Opus 4.5 (Guided tier)

---

## Session Goal

Debug the TikTok downloader "Invalid URL 'None'" error and implement breathable EXVS-powered visual output with real-time progress, file statistics, and storage summary.

---

## Achievements ✅

### 1. Bug Fix: Invalid URL 'None' Error
- **Root Cause**: XPath selectors in `download_v2()`, `download_v3()`, `download_v1()` returned `None` when MusicalDown API changed HTML structure
- **Fix**: Added URL validation before `requests.get()` with early return and error logging
- **Files**: `multitok.py` (lines 242-254, 310-316, 361-373)

### 2. Statistics Tracking
- **Added**: `DownloadStats` dataclass with `files_downloaded`, `bytes_transferred`, `files_skipped`, `files_failed`
- **Methods**: `elapsed()`, `to_json()` for machine-readable output
- **Integration**: All download functions and error handlers increment stats

### 3. Breathable UI (Python)
- **Progress Panel**: Dynamic title showing file count
- **Summary Panel**: Beautiful rich panel with download stats
- **JSON Output**: `__EXVS_STATS__:{json}` line for PowerShell parsing

### 4. PowerShell EXVS Integration
- **Spinner**: During harvest phase (with `| Out-Null` to prevent capture)
- **Progress**: Bucket-level tracking with `Write-SereneProgress`
- **Breakdown**: Video/photo split with `Write-SereneBreakdown`
- **Storage**: Total size summary with NerdFont icons

---

## Traps/Blockers Encountered 🪤

### Trap 1: PowerShell Array Coercion
- **Problem**: `$Urls[0..0]` on single-element array returns characters, not the string
- **Symptom**: "Cannot bind argument to parameter 'Urls' because it is an empty string"
- **Solution**: Used explicit `List[string]` building with foreach loop

### Trap 2: Spinner Output Pollution
- **Problem**: `Write-SereneSpinner` output was captured into function return value
- **Symptom**: Spinner characters appearing in TikTok URLs, causing download failures
- **Solution**: Pipe spinner to `Out-Null` to prevent stdout capture

### Trap 3: Python Encoding (cp1252)
- **Problem**: Python subprocess used `cp1252` encoding which doesn't support NerdFont
- **Symptom**: `UnicodeEncodeError: 'charmap' codec can't encode character`
- **Solution**: Set `$env:PYTHONIOENCODING = "utf-8"` and `legacy_windows=False` in Console

### Trap 4: Panel Repetition
- **Problem**: `rich.Live` panel title repeated horizontally
- **Solution**: Set `transient=True` and reduced refresh rate to 4fps

---

## Decisions Made 🎯

1. **Keep Python-side rich.progress** rather than rewriting in PowerShell - already has transfer speed, ETA
2. **Use `legacy_windows=False`** in Python Console for proper VT100 Unicode support
3. **Explicit array building** with `List[string]` instead of PowerShell slicing
4. **Direct NerdFont icons** instead of `Get-EXGlyph` for reliability in some places

---

## Open Loops 🔄

1. **API Fallback**: v2 (MusicalDown) sometimes fails - could implement auto-fallback to v3
2. **Unapproved Verb Warning**: Module still shows warning on import (cosmetic)
3. **Commit Pending**: Changes ready for git commit and push
