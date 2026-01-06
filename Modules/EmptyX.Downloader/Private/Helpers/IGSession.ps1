# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  IGSession.ps1 :: Instagram Authenticated Session Manager                    ║
# ║  Centralizes Cookie and Session handling for gallery-dl and instaloader      ║
# ╚══════════════════════════════════════════════════════════════════════════════╝

class IGSessionManager {
    static [string] $CookiesPath
    static [string] $InstaloaderSession
    static [bool] $IsInitialized = $false

    # ─────────────────────────────────────────────────────────────────────────────
    # INITIALIZATION
    # ─────────────────────────────────────────────────────────────────────────────

    static [void] Initialize([string]$ForcedCookiesPath) {
        if ([IGSessionManager]::IsInitialized -and -not $ForcedCookiesPath) { return }

        Write-Verbose "[IGSessionManager] Initializing session data..."

        # 1. Resolve Cookies Path
        if ($ForcedCookiesPath) {
            if (Test-Path $ForcedCookiesPath) {
                [IGSessionManager]::CookiesPath = $ForcedCookiesPath
                Write-Verbose "[IGSessionManager] Using explicit cookies: $ForcedCookiesPath"
            }
            else {
                Write-Warning "[IGSessionManager] Explicit cookies file not found: $ForcedCookiesPath"
            }
        }
        else {
            [IGSessionManager]::AutoDetectCookies()
        }

        # 2. Resolve Instaloader Session (Future use)
        # [IGSessionManager]::DetectInstaloaderSession()

        [IGSessionManager]::IsInitialized = $true
    }

    static [void] AutoDetectCookies() {
        $EmptyXFolder = Join-Path $env:APPDATA "EmptyX"
        $CookiePatterns = @(
            "instagram_cookies.txt",
            "www.instagram.com_cookies.txt",
            "www.instagram.com_cookies",
            "instagram.txt",
            "cookies.txt"
        )

        foreach ($Pattern in $CookiePatterns) {
            $TestPath = Join-Path $EmptyXFolder $Pattern
            if (Test-Path $TestPath) {
                [IGSessionManager]::CookiesPath = $TestPath
                Write-Verbose "[IGSessionManager] Auto-detected cookies: $TestPath"
                return
            }
        }

        Write-Verbose "[IGSessionManager] No cookies detected in standard locations."
    }

    # ─────────────────────────────────────────────────────────────────────────────
    # PUBLIC ACCESSORS
    # ─────────────────────────────────────────────────────────────────────────────

    static [hashtable] GetGalleryDLArgs() {
        $ArgList = @{}

        if ([IGSessionManager]::CookiesPath) {
            $ArgList["cookies"] = [IGSessionManager]::CookiesPath
        }

        return $ArgList
    }

    static [hashtable] GetInstaloaderArgs() {
        $ArgList = @{}

        if ([IGSessionManager]::CookiesPath) {
            # Instaloader can import cookies
            # Note: Instaloader prefers session files, but --load-cookies works for one-off
            $ArgList["load-cookies"] = [IGSessionManager]::CookiesPath
        }

        return $ArgList
    }

    static [bool] HasCookies() {
        return -not [string]::IsNullOrEmpty([IGSessionManager]::CookiesPath)
    }

    static [void] EnsureAuthenticated() {
        if (-not [IGSessionManager]::HasCookies()) {
            throw [System.InvalidOperationException] "Authentication required. Please configure cookies.txt in %APPDATA%\EmptyX"
        }
    }
}
