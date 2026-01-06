# Instagram Authentication Guide (Cookie Method)

To avoid "Soft Bans" (401 Unauthorized), this module recommends using **Browser Cookies** instead of logging in directly with your username/password.

## Why Cookies?
When you log in with a browser, Instagram trusts that session. Exporting these cookies allows the script to "impersonate" your browser, significantly reducing the risk of being flagged as a bot.

## Step-by-Step Guide

### 1. Install a Cookie Exporter
You need a browser extension to export cookies in **Netscape/Mozilla format**.
- **Chrome/Edge**: [Get cookies.txt LOCALLY](https://chrome.google.com/webstore/detail/get-cookiestxt-locally/cclelndahbckbenkjhflccgomilekfcg)
- **Firefox**: [Export Cookies](https://addons.mozilla.org/en-US/firefox/addon/export-cookies-txt/)

### 2. Export Your Session
1.  Log in to [Instagram.com](https://www.instagram.com) in your browser.
2.  Open the extension.
3.  Export the cookies for `instagram.com`.
4.  Save the file as `instagram_cookies.txt` in a safe folder (e.g., `C:\Users\YourName\Documents\PowerShell`).

### 3. Configure the Module
Tell EmptyX.Downloader where to find your cookies.

```powershell
Set-DLConfig -Key "InstagramCookiePath" -Value "C:\Path\To\instagram_cookies.txt"
```

### 4. Verify
Run a simple download command. It should work without asking for login.

```powershell
Get-Instagram -Target "instagram"
```

## Security Note
**Never share your `cookies.txt` file.** It contains your live session. Anyone with this file can access your account without a password.
