#!/usr/bin/env python3
"""
ig_followings.py :: Instagram Followings Fetcher
Uses instaloader to fetch the list of accounts a user follows.

Usage:
    python ig_followings.py <username> [--cookies <file>] [--browser-cookies <browser>] [--session <session_file>] [--limit <N>]
"""

import argparse
import http.cookiejar
import json
import os
from pathlib import Path
import random
import sys
import time
from typing import Optional, Tuple

import instaloader


def get_session_path() -> Path:
    """Get default session file path."""
    appdata = os.environ.get("APPDATA", os.path.expanduser("~"))
    return Path(appdata) / "EmptyX" / "instaloader_session"


def _parse_browser_spec(spec: str) -> Tuple[str, Optional[str], Optional[str], Optional[str], str]:
    """Parse gallery-dl style browser spec: BROWSER[/DOMAIN][+KEYRING][:PROFILE][::CONTAINER]."""
    browser, _, profile = (spec or "").strip().partition(":")
    browser, _, keyring = browser.partition("+")
    browser, _, domain = browser.partition("/")
    if profile and profile.startswith(":"):
        container = profile[1:]
        profile = None
    else:
        profile, _, container = profile.partition("::")
    return (
        browser.lower(),
        profile or None,
        keyring or None,
        container or None,
        domain or ".instagram.com",
    )


def _sync_cookies_to_loader(L: instaloader.Instaloader, cookies) -> int:
    """Copy Instagram cookies into Instaloader's HTTP session and count synced cookies."""
    jar = L.context._session.cookies
    count = 0
    for cookie in cookies:
        if cookie.domain and "instagram.com" not in cookie.domain.lower():
            continue
        if hasattr(jar, "set"):
            jar.set(
                cookie.name,
                cookie.value,
                domain=cookie.domain,
                path=cookie.path,
            )
        else:
            jar.set_cookie(cookie)
        count += 1
    return count


def _verify_loader_login(L: instaloader.Instaloader, source_label: str) -> None:
    """Verify loaded cookies against Instagram session state."""
    test_username = L.test_login()
    if test_username:
        print(f"[INFO] Verified session for user: {test_username}", file=sys.stderr)
        L.context.username = test_username
    else:
        print(
            f"[WARNING] Cookies loaded from {source_label} but test_login failed. Session might be invalid.",
            file=sys.stderr,
        )


def _load_browser_cookies(L: instaloader.Instaloader, browser_spec: str) -> bool:
    """Extract Instagram cookies from a local browser via gallery_dl.cookies."""
    try:
        from gallery_dl import cookies as gdl_cookies

        spec_tuple = _parse_browser_spec(browser_spec)
        extracted = gdl_cookies.load_cookies(spec_tuple)
        count = _sync_cookies_to_loader(L, extracted)
        if count == 0:
            print(
                f"[WARNING] No Instagram cookies extracted from '{browser_spec}'. "
                "If using Chrome/Edge on Windows, close the browser or export cookies.txt via Set-IGAuth -CookiePath.",
                file=sys.stderr,
            )
            return False
        print(f"[INFO] Synced {count} Instagram cookie(s) from browser '{browser_spec}'", file=sys.stderr)
        _verify_loader_login(L, f"browser '{browser_spec}'")
        return True
    except Exception as e:
        print(
            f"[ERROR] Failed to load browser cookies from '{browser_spec}': {e}. "
            "On Windows, try Firefox or export Netscape cookies.txt via Set-IGAuth -CookiePath.",
            file=sys.stderr,
        )
        return False


def get_followings(
    username: str,
    session_file: Optional[str] = None,
    cookies_file: Optional[str] = None,
    limit: int = 0,
    delay: float = 0.0,
    browser_cookies: Optional[str] = None,
) -> list[str]:
    """
    Fetch all usernames that 'username' is following.

    Args:
        username: Target Instagram username to get followings from.
        session_file: Path to instaloader session file (pickled).
        cookies_file: Path to Netscape/Mozilla cookies.txt.
        limit: Maximum number of followings to fetch (0 = all).
        delay: Base delay in seconds between requests.
        browser_cookies: Browser spec (e.g. 'firefox', 'firefox:ig-archive', 'chrome').

    Returns:
        List of usernames the target user is following.
    """
    L = instaloader.Instaloader()

    # Auth precedence: cookies_file > browser_cookies > session_file
    if cookies_file and os.path.exists(cookies_file):
        try:
            cj = http.cookiejar.MozillaCookieJar(cookies_file)
            cj.load(ignore_discard=True, ignore_expires=True)
            _sync_cookies_to_loader(L, cj)
            print(f"[INFO] Synced cookies from {cookies_file}", file=sys.stderr)
            _verify_loader_login(L, cookies_file)
        except Exception as e:
            print(f"[ERROR] Failed to load cookies: {e}", file=sys.stderr)
    elif browser_cookies:
        _load_browser_cookies(L, browser_cookies)
    elif session_file:
        session_path = Path(session_file)
        if session_path.exists():
            try:
                session_user = session_path.stem.replace("session-", "")
                L.load_session_from_file(session_user, str(session_path))
                print(f"[INFO] Loaded session for @{session_user}", file=sys.stderr)
            except Exception as e:
                print(f"[WARN] Could not load session: {e}", file=sys.stderr)

    try:
        profile = instaloader.Profile.from_username(L.context, username)

        if profile.is_private and not profile.followed_by_viewer:
            print(f"[ERROR] @{username} is private and you don't follow them", file=sys.stderr)
            return []

        print(f"[INFO] Fetching followings for @{username}...", file=sys.stderr)
        print(f"[DEBUG] Profile: {profile.username} (ID: {profile.userid})", file=sys.stderr)
        print(f"[DEBUG] Followees count: {profile.followees}", file=sys.stderr)
        print(
            f"[DEBUG] Is Private: {profile.is_private}, Followed by Viewer: {profile.followed_by_viewer}",
            file=sys.stderr,
        )

        followings: list[str] = []
        count = 0

        for followee in profile.get_followees():
            followings.append(followee.username)
            count += 1

            if count % 20 == 0:
                print(f"[INFO] Fetched {count} followings...", file=sys.stderr)

            actual_delay = delay if delay > 0 else 1.0
            time.sleep(actual_delay + random.uniform(0, 0.5))

            if limit > 0 and count >= limit:
                break

        print(f"[INFO] Total: {len(followings)} followings", file=sys.stderr)
        return followings

    except instaloader.exceptions.ProfileNotExistsException:
        print(f"[ERROR] Profile @{username} does not exist", file=sys.stderr)
        return []
    except instaloader.exceptions.LoginRequiredException:
        print("[ERROR] Login required. Run Set-IGAuth -Browser firefox or Set-IGAuth -CookiePath <cookies.txt>", file=sys.stderr)
        return []
    except instaloader.exceptions.ConnectionException as e:
        if "401 Unauthorized" in str(e) or "Please wait" in str(e):
            print(
                "[ERROR] Rate Limit/Soft Ban: Instagram blocked the request. Try again later or refresh browser cookies.",
                file=sys.stderr,
            )
        else:
            print(f"[ERROR] Connection failed: {e}", file=sys.stderr)
        return []
    except Exception as e:
        error_str = str(e)
        if "401 Unauthorized" in error_str or "Please wait" in error_str:
            print("[ERROR] Rate Limit/Soft Ban: Instagram blocked the request.", file=sys.stderr)
        else:
            print(f"[ERROR] {type(e).__name__}: {e}", file=sys.stderr)
        return []


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Fetch Instagram followings list",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    python ig_followings.py esc.yudaa
    python ig_followings.py esc.yudaa --limit 100
    python ig_followings.py esc.yudaa --cookies cookies.txt
    python ig_followings.py esc.yudaa --browser-cookies firefox:ig-archive
    python ig_followings.py esc.yudaa --session session-myuser
""",
    )
    parser.add_argument("username", help="Instagram username to get followings from")
    parser.add_argument("--session", "-s", help="Path to session file")
    parser.add_argument("--cookies", "-c", help="Path to cookies.txt")
    parser.add_argument("--browser-cookies", "-b", help="Browser to extract cookies from (e.g. firefox, firefox:profile, chrome)")
    parser.add_argument("--limit", "-l", type=int, default=0, help="Limit number of results (0=all)")
    parser.add_argument("--delay", "-d", type=float, default=0.0, help="Delay between requests (seconds)")
    parser.add_argument("--json", "-j", action="store_true", help="Output as JSON array")
    return parser


def main() -> None:
    parser = _build_parser()
    args = parser.parse_args()

    followings = get_followings(
        args.username,
        session_file=args.session,
        cookies_file=args.cookies,
        limit=args.limit,
        delay=args.delay,
        browser_cookies=args.browser_cookies,
    )

    if args.json or not sys.stdout.isatty():
        print(json.dumps(followings))
    else:
        for user in followings:
            print(user)


if __name__ == "__main__":
    main()
