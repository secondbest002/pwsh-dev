# Caveman Review Checklist — `EmptyX.Downloader` (Instagram Subsystem)

> Terse line-accurate index for Antigravity implementation & PR verification.  
> Legend: `🔴 bug` (broken behavior) | `🟡 risk` (fragile/silent hazard) | `🔵 nit` (cleanup/perf)

---

## Python Core (`Modules/EmptyX.Downloader/Private/Resources/Python/`)

- [ ] `core/engines/instagram.py:L29-36`: 🔴 bug: `_resolve_binary()` runs stale `.venv` `gallery-dl` (`1.31.10`) while `Resolve-DLTool`/`Set-IGAuth` check global (`1.32.1`). Sync `.venv` via `requirements.txt` hash + upgrade command, and report active `.venv` version in `Get-IGAuth`.
- [ ] `core/engines/instagram.py:L48-55`: 🔴 bug: `parse_username()` doesn't strip query/fragment (`?igsh=...`), corrupting built `/posts/` URLs and misparsing `/stories/highlights/<id>/`. Use `urllib.parse.urlparse()` + username regex guard.
- [ ] `core/engines/instagram.py:L65`: 🟡 risk: `build_target_urls()` skips profile expansion only for `/p/`, `/reel/`, `/stories/`, missing `/reels/<id>/`, `/tv/`, `/stories/highlights/`. Expand direct-URL matcher.
- [ ] `core/engines/instagram.py:L127,L171-172`: 🔴 bug: `if process.returncode != 0: pass` and immutable `overall_success = True` swallow all failures. Track section exit codes, classify error category, set `overall_success = False`, and short-circuit remaining sections on account-wide fatal errors (`401`/`404`/`429`/cookie lock).
- [ ] `core/engines/instagram.py:L143-150`: 🟡 risk: `subprocess.Popen(..., text=True)` lacks `encoding="utf-8", errors="replace"`, risking `UnicodeDecodeError` on Windows codepages. Add explicit UTF-8 + replace.
- [ ] `core/engines/instagram.py:L178-179`: 🔴 bug: `except Exception` prints error without setting `overall_success = False`. Flip `overall_success = False` and record `EXECUTION_ERROR`.
- [ ] `core/engines/instagram.py:L183-189`: 🔴 bug: `history.add()` omits `VideoId` and writes `"Success": True` on failed runs. Include `"VideoId": username`, real `Success` boolean, and `ErrorCategory`.
- [ ] `core/engines/instagram.py:L297-303`: 🔴 bug: `effective_cookie` beats `effective_browser` even when CLI passed `browser_cookies`, and missing explicit `cookies_file` silently drops to anonymous mode. Enforce CLI > Config precedence and fail fast on missing explicit cookie file.
- [ ] `main.py:L90-109`: 🟡 risk: Only exits `0` or `1`, unable to signal auth (`2`) vs rate-limit (`3`) to PowerShell `Safety.ps1`. Return structured exit codes (`0`/`1`/`2`/`3`).
- [ ] `core/history.py:L36-38`: 🔴 bug: Deduplicates solely on `VideoId` (`None` for Instagram), causing unbounded duplicate entries. Deduplicate on `(Platform, VideoId)`.
- [ ] `gallery-dl.conf:L7,L10,L12`: 🔴 bug: Hardcoded `"user-strategy": ["info", "web"]`, stale `Chrome/133.0.0.0` UA, and manual `Accept-Encoding` break against Instagram API updates and fingerprint checks. Remove hardcoded overrides; rely on `gallery-dl` maintained defaults.
- [ ] `requirements.txt:L1-6`: 🟡 risk: `gallery-dl` unpinned and `instaloader` missing despite `ig_followings.py` dependency. Add `gallery-dl>=1.32.0` and `instaloader>=4.14`.

---

## PowerShell Public & Core (`Modules/EmptyX.Downloader/`)

- [ ] `Public/Get-Instagram.ps1:L119-120`: 🔴 bug: `[switch]$NoSort` and `[switch]$EmergencyMode` declared but unused; `IGHarvest` emergency pacing is a no-op. Forward `-EmergencyMode` to `--emergency-mode` and remove/document `-NoSort`.
- [ ] `Public/Get-Instagram.ps1:L180-210`: 🔴 bug: Config `InstagramCookiePath` overrides explicit CLI `-BrowserCookies`; missing explicit `-Cookies` silently degrades to anonymous mode; no pre-flight check for `-Stories`/`-Highlights` or anonymous warning. Fix precedence and add pre-flight guard.
- [ ] `Public/Get-Instagram.ps1:L218-231`: 🟡 risk: Never checks `Get-SafetyStatus` before running or records `New-SafetyStrike` on rate-limit exit code `3`. Wire `Safety.ps1` pre-check and strike recording.
- [ ] `Public/Get-IGAuth.ps1:L27-32`: 🔴 bug: Checks `$Browser` before `$CookieFileExists`—exact inverse of `Get-Instagram.ps1:L205-210` and `instagram.py:L300-303`. Align precedence across all 3 files and show `.venv` `gallery-dl` version.
- [ ] `Public/Set-IGAuth.ps1:L72-78`: 🟡 risk: Verifies global `gallery-dl` via `Resolve-DLTool` instead of `.venv` binary. Check `.venv` binary version too.
- [ ] `Private/Core/PythonEnv.ps1:L36-53`: 🔴 bug: Static `.installed` marker permanently prevents `.venv` upgrades when `requirements.txt` updates. Replace with SHA-256 hash marker of `requirements.txt` + add upgrade switch.
- [ ] `Private/Core/PythonEnv.ps1:L83-91`: 🟡 risk: Mutates session-wide `$env:PYTHONPATH` and `$env:PYTHONIOENCODING` permanently. Save/restore in `try/finally`.
- [ ] `Private/Core/History.ps1:L75-78`: 🔴 bug: Indexes by `"$($Record.Platform):$($Record.VideoId)"` (all Instagram entries collide on `"Instagram:"`) and never reloads after Python mutates `history.json`. Reload on file mtime change and align `VideoId` schema.
- [ ] `Private/Engines/Instagram/IGHarvest.ps1:L79-96`: 🟡 risk: `Get-IGFollowings` ignores `InstagramBrowser` config completely. Warn clearly or bridge browser cookies.
- [ ] `Private/Engines/Instagram/IGHarvest.ps1:L276-280`: 🔴 bug: `-SkipDownloaded` reads `.VideoId` (always `$null` for Instagram), so it never skips anything. Match `VideoId`/`Account` where `Success -eq $true`.
- [ ] `EmptyX.Downloader.psm1:L120`: 🔵 nit: Eager `Initialize-DLPython` at module import inflates profile startup (`13.3s` observed). Defer to existing lazy init in `Invoke-DLPython`.
- [ ] `Private/Helpers/IGSession.ps1` & `Private/Engines/Instagram/IGHelpers.ps1:L72-140`: 🔵 nit: Orphaned `IGSessionManager` (0 prod callers) + legacy `Initialize-IGSession` fragment auth into 4 code paths. Consolidate onto `Set-IGAuth`/`Get-IGAuth`.
- [ ] `Docs/03-Instagram-Engine.md` & `Docs/Instagram-Cookies.md`: 🔵 nit: Docs claim unimplemented "Iron Dome" features and instruct legacy `Set-DLConfig`. Sync docs with actual architecture.
- [ ] `Tests/EmptyX.Downloader.Tests.ps1` & `AUDIT_SCORECARD.md`: 🔴 bug: Mock-only test suite hides all P0 Python/auth bugs behind a `95/100` score. Add real Python unit tests + PowerShell contract tests before rescoring.
