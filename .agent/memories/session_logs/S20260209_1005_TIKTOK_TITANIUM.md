## Session Checkpoint

[[ S__ |
@focus: Implementing "Titanium Core" for TikTok (Safety & Scraper bypassing)
@status: Complete (Phase 1-4) / Refinement Pending (Phase 5)

@decided:
- Use Playwright with Stealth for profile discovery (The Scout).
- Use Cobalt API as primary downloader with watermark-free media (The Harvester).
- Implement Titanium Dome in `safety.py` for specialized TikTok survival protocols.
- Use Hybrid reliability architecture (Cobalt rotation + Authenticated yt-dlp fallback).

@pending:
- Implement Cobalt Instance Rotation (Phase 5).
- Add authenticated cookie support to `yt-dlp` fallback in `harvester.py`.
- Live testing of Titanium Core on large profiles.

!checkpoint ]]

### Summary of Work
- Created `scout.py` (TikTokScout) and `harvester.py` (CobaltHarvester).
- Extended `safety.py` with `TikTokSentinel` and `TitaniumDome`.
- Rewrote `engines/tiktok.py` to orchestrate the new pipeline.
- Updated `Get-TikTok.ps1` with `-MaxVideos`, `-Headless`, and `-SafeMode`.
- Updated documentation `Docs/02-TikTok-Engine.md`.
