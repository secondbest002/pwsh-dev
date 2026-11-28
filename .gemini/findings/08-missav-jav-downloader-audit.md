# EmptyX.Downloader — MissAV / JAV Subsystem Deep Audit Findings (Area #1)

> **Audit Date:** 2026-11-28  
> **Workspace:** `C:\Users\EmptyX\Documents\PowerShell` (`@powershell`)  
> **Target Scope:** `Modules/EmptyX.Downloader` — MissAV / JAV Acquisition Engine, Loopback Proxy, TUI (`missav_tui.py`), PS Bridge (`JAVHarvest.ps1`), and 4 Public Cmdlets  
> **Audit Methodology:** `ponytail-audit` (correctness, security, scale/concurrency, tests, speed, lean) + `caveman-review` index  
> **Verification Executed:** Live Python unittest (`Tests/test_missav_unpack.py`: exit 0, all passed) + headless TUI check (`missav_tui.py --test-headless`: exit 0)  
> **Status:** Audit Complete — Ready for Remediation Blueprint

---

## What This Subsystem Does

The MissAV / JAV subsystem searches and downloads HLS video streams from `missav.ws` / `missav.ai` / `missav.live` using Chrome 124 TLS impersonation (`curl_cffi`), DNS-over-HTTPS (DoH), pure-Python Dean Edwards JS deobfuscation, a local `aiohttp` HLS loopback proxy (`127.0.0.1`) that rewrites playlist/segment/key URLs, and `N_m3u8DL-RE` (with FFmpeg fallback). It exposes a PowerShell CLI (`Get-MissAV` / `Find-MissAV` / `Get-MissAVClipboard` / `Start-MissAV`) and a 4-pane interactive Rich TUI (`missav_tui.py`).

**Assumed Load:** Single-user Windows PowerShell 7 workstation running single-target CLI downloads, batch lists, or interactive TUI search + sequential queue downloads with 8–32 HLS segment threads.

---

## Audited Surface Map

| Layer | File | Role |
| :--- | :--- | :--- |
| **Public CLI** | `Public/Get-MissAV.ps1` (291 L), `Start-MissAV.ps1` (114 L), `Find-MissAV.ps1` (57 L), `Get-MissAVClipboard.ps1` (60 L) | Direct/batch/clipboard/search entry points and TUI launcher |
| **PS Bridge** | `Private/Engines/JAV/JAVHarvest.ps1` (340+ L) | Venv init, CLI args, isolated temp JSON IPC, containment-guarded `-Open`/`-Play` |
| **Python Engine** | `Private/Engines/JAV/missav_engine.py` (1,363 L) | Search scraper, Dean Edwards unpacker, metadata/M3U8 extractor, `HLSLoopbackProxy`, `N_m3u8DL-RE`/FFmpeg runner, NFO/poster writer |
| **Python TUI** | `Private/Engines/JAV/missav_tui.py` (1,769 L) | 4-pane Rich TUI (Search, Details, Queue, Settings) + `WorkerPool` + Windows process suspend/resume |
| **Tests** | `Tests/test_missav_unpack.py` (27 KB) | Unpacker, `build_output_paths`, callback/stop, and Wave 1 TUI worker guard tests |

---

## Findings

### Must Fix (Bugs, Security, Data Loss, Concurrency)

1. **Settings hotkeys `1`–`4` are dead code in `missav_tui.py`, making `folder_by_actress` unreachable** (`Private/Engines/JAV/missav_tui.py:L1479-1494` vs `L1512-1533`)
   - **What this is:** The Settings pane binds keys `1`/`e` (output path), `2`/`r` (resolution), `3`/`t` (threads), and `4` (`folder_by_actress`).
   - **Problem:** Global pane-jump hotkeys `b'1'`–`b'4'` (`L1479-1494`) run **before** `if self.state.active_pane == "settings":` (`L1512`) and `return` immediately. Pressing `1`, `2`, `3`, or `4` in Settings jumps tabs instead of changing the setting; because `folder_by_actress` has **only** hotkey `b'4'` (`L1531`), it cannot be toggled in the TUI at all.
   - **Fix:** Check `if self.state.active_pane == "settings":` before global numeric pane-jump hotkeys (or bind pane jumps to `F1`–`F4` / `Tab`, and give `folder_by_actress` an alphabetic key like `f`).
   - **If we skip it:** Users cannot toggle `Folder by Actress` from the Settings pane and pressing `1`–`3` unexpectedly exits Settings.

2. **`unpack_dean_edwards` hardcodes base 36 instead of radix `a`** (`Private/Engines/JAV/missav_engine.py:L274-275`)
   - **What this is:** Pure-Python Dean Edwards JS unpacker decoding `eval(function(p,a,c,k,e,d)...)` blocks to extract M3U8 URLs.
   - **Problem:** `elif a <= 36: return int(token, 36)` always parses tokens in base 36 even when `a` is between `11` and `35` (e.g., `a=16`, `a=24`, `a=32`), mapping tokens to the wrong dictionary indices in `k`.
   - **Fix:** Change `return int(token, 36)` to `return int(token, a)`.
   - **If we skip it:** If MissAV packs a video page with any radix `11 <= a <= 35`, stream URL extraction silently produces garbage and fails.

3. **Path traversal & Windows reserved-name gaps in `build_output_paths`** (`Private/Engines/JAV/missav_engine.py:L800-814`)
   - **What this is:** Constructs the destination subfolder (when `-FolderByActress` is enabled) and output `.mp4` filename from scraped page metadata (`actresses[0]`, `code`, `title`).
   - **Problem:** `re.sub(r'[\\/*?:"<>|]', "", ...)` strips path separators, but does not block `..` (an actress name of `..` escapes `base_output_dir` via `os.path.join`), does not strip trailing dots/spaces (invalid on Windows NTFS), does not guard Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`LPT9`), and does not sanitize `resolved_code`.
   - **Fix:** Strip trailing dots/spaces, reject `.`/`..` and Windows reserved names (prefixing `_`), sanitize `resolved_code`, and assert `os.path.commonpath([base_abs, target_abs]) == base_abs`.
   - **If we skip it:** Malformed or hostile metadata can fail NTFS writes or write outside the configured output directory.

4. **Rich markup injection in CLI cards and search tables** (`Private/Engines/JAV/missav_engine.py:L110-151,L233-254,L1303`)
   - **What this is:** Displays scraped video titles, actress names, search queries, and error messages with Rich.
   - **Problem:** `title`, `actress_str`, `query`, and `result_obj['error']` are interpolated raw into Rich markup strings (`f"[bold white]{title}[/]"`, `f"[bold magenta]\"{query}\"[/]"`). JAV titles routinely contain square brackets like `[Uncensored]` or `[1080p]`, which Rich parses as markup tags — stripping text or raising `MarkupError`.
   - **Fix:** Wrap untrusted/scraped strings with `rich.markup.escape(...)` (or use `rich.text.Text(...)`) before rendering.
   - **If we skip it:** Titles with brackets render corrupted or crash the CLI display.

5. **Unsynchronized state mutations & out-of-order search/metadata thread races in `missav_tui.py`** (`Private/Engines/JAV/missav_tui.py:L555,L579,L1518-1542`)
   - **What this is:** Settings toggles mutate `self.state.settings` and `status_msg`, while `start_search` and `fetch_metadata_async` spawn daemon threads on every query/selection.
   - **Problem:** (a) Settings mutations (`L1518-1542`) modify `self.state.settings` and `self.state.status_msg` without acquiring `self.state.lock` while `WorkerPool` reads them concurrently. (b) Spawning a fresh search/meta thread without a monotonic request generation counter allows a slower earlier search to overwrite newer `self.state.search_results`.
   - **Fix:** Guard all `self.state.settings` / `status_msg` writes under `with self.state.lock:`, and stamp each search with an incrementing `search_seq` so stale threads discard their results.
   - **If we skip it:** Rapidly typing/searching or toggling settings during active downloads causes race conditions and stale search lists.

---

### Should Fix (Resource Leaks, Fragility, Parity, Missing Tests)

6. **Leaked `curl_cffi` `Session` handles in `search_missav` and `fetch_missav_data`** (`Private/Engines/JAV/missav_engine.py:L180,L372`)
   - **What this is:** Creates `session = requests.Session(impersonate="chrome124")` on every search and metadata lookup.
   - **Problem:** Neither function closes `session` (`with requests.Session(...) as session:` is not used). In `missav_tui.py`, scrolling through search results calls `fetch_missav_data` repeatedly, leaking underlying libcurl sockets/handles for the lifetime of the TUI.
   - **Fix:** Use `with requests.Session(impersonate="chrome124") as session:` in both functions.
   - **If we skip it:** Long TUI sessions accumulate open sockets and memory.

7. **Hardcoded 10 MB minimum file size treats valid short clips as failed** (`Private/Engines/JAV/missav_engine.py:L925`)
   - **What this is:** Validates `N_m3u8DL-RE` output before deciding whether to fall back to FFmpeg.
   - **Problem:** `os.path.getsize(out_mp4_path) > 10 * 1024 * 1024` rejects any legitimate short video or preview under 10 MB, triggering an unnecessary FFmpeg re-download even when `N_m3u8DL-RE` exited 0 cleanly.
   - **Fix:** Lower the sanity floor (e.g., `> 64 * 1024` bytes) or validate via `ffprobe`/MP4 header check when `returncode == 0`.
   - **If we skip it:** Short videos always download twice (once with `N_m3u8DL-RE`, then again with FFmpeg).

8. **TOCTOU port race in `HLSLoopbackProxy._find_free_port`** (`Private/Engines/JAV/missav_engine.py:L530-533,L558`)
   - **What this is:** Picks an ephemeral localhost port by binding and closing a temporary socket before `web.TCPSite` binds it later.
   - **Problem:** Between closing the socket (`L533`) and `site.start()` (`L559`), another local process (or concurrent download) can claim the same port, causing `OSError: Address already in use`.
   - **Fix:** Bind `web.TCPSite(self.runner, "127.0.0.1", 0)` and read the assigned port from `self.site._server.sockets[0].getsockname()[1]` after `await self.site.start()`.
   - **If we skip it:** Concurrent downloads occasionally fail on startup with a port-bind collision.

9. **`Start-MissAV` does not forward `-DoHUrl`, `-Proxy`, or `-Threads` to `missav_tui.py`** (`Public/Start-MissAV.ps1:L37-49,L96-104`)
   - **What this is:** PowerShell launcher for `missav_tui.py`.
   - **Problem:** Unlike `Get-MissAV` and `Find-MissAV`, `Start-MissAV` exposes no `-DoHUrl`, `-Proxy`, or `-Threads` parameters, forcing users behind a proxy or custom DoH resolver to edit config files manually.
   - **Fix:** Add optional `-DoHUrl`, `-Proxy`, and `-Threads` parameters to `Start-MissAV.ps1` (and its lazy stub in `EmptyX.Downloader.psm1`) and forward them to `missav_tui.py`.
   - **If we skip it:** CLI/TUI parameter parity remains broken for proxied environments.

10. **No Pester unit tests for MissAV PowerShell cmdlets & bridge** (`Public/*MissAV*.ps1`, `Private/Engines/JAV/JAVHarvest.ps1`)
    - **What this is:** Only Python tests (`Tests/test_missav_unpack.py`) exist for MissAV; there is no `Tests/Unit/MissAV.Tests.ps1` (unlike `LeakGallery.Tests.ps1` and `Instagram.Tests.ps1`).
    - **Problem:** PowerShell parameter sets, clipboard regex parsing, `JAVHarvest.ps1` containment guards, and lazy-loader stub parity are untested by `Invoke-Pester`.
    - **Fix:** Add `Tests/Unit/MissAV.Tests.ps1` covering cmdlet exports/aliases, clipboard regex extraction, and `JAVHarvest.ps1` post-download path/extension guards.
    - **If we skip it:** PowerShell-layer regressions in MissAV go unnoticed by CI Pester runs.

---

### Nice to Have

11. **Monolithic `missav_tui.py` (1,769 L) duplicates TUI chrome planned for `exvs_tui`** (`Private/Engines/JAV/missav_tui.py`)
    - **What this is:** Standalone TUI implementing its own `msvcrt` key loop, layout chrome, and modal input buffer.
    - **Problem:** Shares the same boilerplate as `ig_tui.py` and `ConfigTUI.py`, making fixes like Finding #1 and #5 harder to maintain across 3 TUIs.
    - **Fix:** Migrate shared key-handling and layout chrome to `Private/exvs_tui` once Blueprint 11 is implemented.
    - **If we skip it:** Ongoing maintenance overhead across three separate TUI codebases.

---

## Verdict & Lean Summary

- **Verdict:** **Action Required.** Fix Finding #1 (dead Settings hotkeys `1`–`4` in `missav_tui.py`), Finding #2 (`unpack_dean_edwards` radix `a`), Finding #3 (`build_output_paths` traversal/Windows reserved names), and Finding #4 (Rich markup escaping) first.
- **Lean:** Extracting shared TUI primitives into `exvs_tui` (Blueprint 11) can trim ~300–400 duplicated lines from `missav_tui.py`.
- **Not checked:** Live network scraping against `missav.ws` and live `N_m3u8DL-RE`/FFmpeg segment downloads (offline audit; verified via `test_missav_unpack.py` + `missav_tui.py --test-headless`).

---

## Caveman-Review Index

- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_tui.py:L1479-1494,L1512-1533`: 🔴 bug: global `b'1'`–`b'4'` pane jumps intercept before `settings` pane handler; `folder_by_actress` (`b'4'`) is unreachable. Handle `settings` pane before pane-jump keys or move pane jumps to `F1`–`F4`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L274-275`: 🔴 bug: `int(token, 36)` hardcodes base 36 instead of radix `a`. Use `int(token, a)`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L800-814`: 🔴 bug: `build_output_paths` misses `..` traversal in `actresses[0]`, trailing dots/spaces, and Windows reserved names (`CON`/`NUL`). Normalize, guard reserved names, and verify `commonpath`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L110-151,L233-254,L1303`: 🔴 bug: unescaped scraped `title`/`query`/`error` in Rich markup breaks on `[Uncensored]`/`[1080p]`. Wrap with `rich.markup.escape()`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_tui.py:L555,L579,L1518-1542`: 🟡 risk: unsynchronized `state.settings` mutations without `state.lock` and unversioned search threads allow stale overwrites. Lock writes and add `search_seq`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L180,L372`: 🟡 risk: `requests.Session` never closed; leaks libcurl handles in TUI. Use `with requests.Session(...) as session:`.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L925`: 🟡 risk: hardcoded 10 MB size threshold fails valid short clips and triggers FFmpeg re-download. Lower floor to 64 KB or check MP4 header.
- `Modules/EmptyX.Downloader/Private/Engines/JAV/missav_engine.py:L530-533,L558`: 🟡 risk: TOCTOU port race in `_find_free_port`. Bind port `0` directly in `TCPSite` and read bound port.
- `Modules/EmptyX.Downloader/Public/Start-MissAV.ps1:L37-49,L96-104`: 🟡 risk: missing `-DoHUrl`/`-Proxy`/`-Threads` forwarding to `missav_tui.py`. Add optional params and mirror in `.psm1` stub.
- `Modules/EmptyX.Downloader/Tests/`: 🟡 risk: zero Pester tests for MissAV PS cmdlets and `JAVHarvest.ps1`. Add `Tests/Unit/MissAV.Tests.ps1`.
