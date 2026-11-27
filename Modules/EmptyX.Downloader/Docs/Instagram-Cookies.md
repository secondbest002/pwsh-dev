# Instagram Authentication Guide (Cookie & Browser Session)

To avoid unauthenticated `401 Unauthorized` or deprecated `/web/search/topsearch/` `404` failures, `EmptyX.Downloader` uses your authenticated Instagram session via either an exported Netscape `cookies.txt` file or direct browser profile extraction (`--cookies-from-browser`).

## Authentication Precedence
`Get-Instagram`, `Get-IGAuth`, `Test-IGAuth`, and the Python core enforce one canonical 5-tier precedence order:
1. Explicit CLI `-Cookies <path>` (fails fast with exit code `2` if the file is missing)
2. Explicit CLI `-BrowserCookies <browser[:profile]>` (plus optional `-BrowserProfile <name>`)
3. Saved `InstagramCookiePath` (via `Set-IGAuth -CookiePath`, if the file exists)
4. Saved `InstagramBrowser` (via `Set-IGAuth -Browser` / `-BrowserProfile`)
5. Anonymous mode (public posts/reels only, with pre-flight warning; `-Stories` and `-Highlights` fail fast)

## Option A: Exported Netscape `cookies.txt` (Recommended for Windows)
Modern Windows Chromium browsers (`chrome`, `edge`, `brave`, `opera`, `vivaldi`; Chromium v127+) enforce SQLite file locks while running and App-Bound Encryption (DPAPI), which frequently prevents direct cookie extraction. Exporting a Netscape `cookies.txt` file avoids browser locks and DPAPI decryption errors entirely.

1. Log in to [Instagram.com](https://www.instagram.com) in your browser.
2. Export cookies for `instagram.com` in **Netscape/Mozilla format** (for example using *Get cookies.txt LOCALLY* on Chromium or *Export Cookies* on Firefox).
3. Save the file to a secure path (e.g., `C:\Users\<You>\Documents\PowerShell\instagram_cookies.txt`).
4. Register the cookie file with `Set-IGAuth` (`ig-auth`):
   ```powershell
   Set-IGAuth -CookiePath "C:\Path\To\instagram_cookies.txt"
   ```

## Option B: Dedicated Firefox Profile (`--cookies-from-browser`)
Firefox does not use Chromium's Windows App-Bound Encryption, making a dedicated Firefox profile reliable for direct browser extraction:
```powershell
Set-IGAuth -Browser firefox
# Or target an isolated archival profile:
Set-IGAuth -Browser firefox -BrowserProfile "ig-archive"
```
If you still choose a Chromium browser (`Set-IGAuth -Browser chrome -BrowserProfile "Profile 2"`), close all browser processes before archiving or fall back to `cookies.txt`.

## Verify Configuration & Pre-Flight Health Check
Check active auth precedence and module `.venv` vs global PATH `gallery-dl` versions:
```powershell
Get-IGAuth   # alias: ig-status
```
Validate Netscape headers, `.instagram.com` cookies (`sessionid`, `ds_user_id`, `csrftoken`), expiry (`<= 7 days` warning or expired check), and Chromium lock hazards:
```powershell
Test-IGAuth  # alias: ig-check
# Optional non-destructive live probe (--simulate --range 1-1):
Test-IGAuth -Online
```
Keep module `.venv` tools (`gallery-dl`, `yt-dlp`, `instaloader`, `curl-cffi`) up to date:
```powershell
Update-DLTools  # alias: dl-update
```

## Security Note
**Never share or commit your `cookies.txt` file.** It contains your live session tokens (`sessionid`, `csrftoken`, `ds_user_id`). Both `Test-IGAuth` output and diagnostic logs in `%APPDATA%\EmptyX\Downloader\logs\ig-YYYYMMDD.log` automatically redact cookie values and authorization headers.
