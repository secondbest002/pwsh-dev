# Lesson 038: yt-dlp Mobile Video API Quality Caps

## The Trap
When trying to avoid bot-flagging or CAPTCHAs, it is common to enforce `android` or `ios` client spoofing via `opts["extractor_args"]["youtube"] = {"player_client": ["android", "ios"]}`.
This inadvertently causes a forced resolution cap natively from YouTube. Mobile API endpoints serve highly-compressed formats (360p or 480p) to conserve bandwidth, causing yt-dlp to fail back and ignore the `best` or `1080p` requested configurations.

## The Solution
Rely on `yt-dlp`'s highly-optimized default streaming client router. Do not force specific mobile clients unless targeting mobile-exclusive endpoints (e.g. YouTube Shorts metadata).
To reliably bypass Bot-Verification challenges like the elusive `n parameter` without resorting to mobile APIs, ensure the Javascript Challenge solver has a robust execution environment.

```python
# The Trap
opts["extractor_args"] = {"youtube": {"player_client": ["android"]}}

# The Solution
# Remove player_client overriding.
opts["extractor_args"] = {}

# Ensure you have a valid and fast JavaScript execution environment installed for JS challenges.
opts["js_runtimes"] = {"deno": {}}

# Enable experimental components to keep challenge solvers up-to-date natively within yt-dlp
opts["remote_components"] = ["ejs:github"]
```

## The Why
Video APIs analyze the "User-Agent" and expected decoding capabilities. Mobile endpoints simply do not return 1080p stream manifest links in `.json` responses because mobile clients aren't expected to pull high-bitrate streaming blobs globally. By falling back to desktop clients, `yt-dlp` receives the complete stream array. The "n signature" challenge that causes errors on Desktop endpoints exists explicitly to enforce Javascript telemetry on heavy formats. Bypassing it via `deno` + `ejs` allows native extraction.
