#!/usr/bin/env python3
"""
ig_followings.py :: Instagram Followings Fetcher
Uses instaloader to fetch the list of accounts a user follows.

Usage:
    python ig_followings.py <username> [--session <session_file>] [--limit <N>]
    
Examples:
    python ig_followings.py esc.yudaa
    python ig_followings.py esc.yudaa --limit 100
"""

import instaloader
import argparse
import json
import sys
import os
import time
import random
import http.cookiejar
from pathlib import Path

def get_session_path() -> Path:
    """Get default session file path."""
    appdata = os.environ.get('APPDATA', os.path.expanduser('~'))
    return Path(appdata) / 'EmptyX' / 'instaloader_session'

def get_followings(username: str, session_file: str = None, cookies_file: str = None, limit: int = 0, delay: float = 0.0) -> list[str]:
    """
    Fetch all usernames that 'username' is following.
    
    Args:
        username: Target Instagram username to get followings from
        session_file: Path to instaloader session file (for private accounts)
        limit: Maximum number of followings to fetch (0 = all)
    
    Fetch all usernames that 'username' is following.
    
    Args:
        username: Target Instagram username to get followings from
        session_file: Path to instaloader session file (pickled)
        cookies_file: Path to Netscape/Mozilla cookies.txt
        limit: Maximum number of followings to fetch (0 = all)
        delay: Base delay in seconds between requests
    
    Returns:
        List of usernames the target user is following
    """
    L = instaloader.Instaloader()
    
    # Cookie Auth (Priority)
    if cookies_file and os.path.exists(cookies_file):
        try:
            cj = http.cookiejar.MozillaCookieJar(cookies_file)
            cj.load(ignore_discard=True, ignore_expires=True)
            
            # Sync cookies to Instaloader session
            for cookie in cj:
                L.context._session.cookies.set(
                    cookie.name, 
                    cookie.value, 
                    domain=cookie.domain, 
                    path=cookie.path
                )
            
            print(f"[INFO] Synced cookies from {cookies_file}", file=sys.stderr)
            
            # Verify login status
            test_username = L.test_login()
            if test_username:
                print(f"[INFO] Verified session for user: {test_username}", file=sys.stderr)
                L.context.username = test_username
            else:
                print(f"[WARNING] Cookies loaded but test_login failed. Session might be invalid.", file=sys.stderr)
                
        except Exception as e:
            print(f"[ERROR] Failed to load cookies: {e}", file=sys.stderr)

    # Session File (Fallback)
    elif session_file:
        session_path = Path(session_file)
        if session_path.exists():
            try:
                session_user = session_path.stem.replace('session-', '')
                L.load_session_from_file(session_user, str(session_path))
                print(f"[INFO] Loaded session for @{session_user}", file=sys.stderr)
            except Exception as e:
                print(f"[WARN] Could not load session: {e}", file=sys.stderr)
    
    try:
        # Get profile
        profile = instaloader.Profile.from_username(L.context, username)
        
        # Check if we can access followings
        if profile.is_private and not profile.followed_by_viewer:
            print(f"[ERROR] @{username} is private and you don't follow them", file=sys.stderr)
            return []
        
        # Fetch followings
        followings = []
        count = 0
        
        print(f"[INFO] Fetching followings for @{username}...", file=sys.stderr)
        
        # Debug: Check profile stats
        print(f"[DEBUG] Profile: {profile.username} (ID: {profile.userid})", file=sys.stderr)
        print(f"[DEBUG] Followees count: {profile.followees}", file=sys.stderr)
        print(f"[DEBUG] Is Private: {profile.is_private}, Followed by Viewer: {profile.followed_by_viewer}", file=sys.stderr)
        
        followings = []
        count = 0
        
        # Iterate over followees
        # Instaloader handles pagination automatically
        for followee in profile.get_followees():
            followings.append(followee.username)
            count += 1
            
            # Progress indicator (on stderr)
            if count % 20 == 0:
                print(f"[INFO] Fetched {count} followings...", file=sys.stderr)
            
            # Throttling
            actual_delay = delay if delay > 0 else 1.0
            time.sleep(actual_delay + random.uniform(0, 0.5))
            
            # Limit check
            if limit > 0 and count >= limit:
                break
        
        print(f"[INFO] Total: {len(followings)} followings", file=sys.stderr)
        return followings
        
    except instaloader.exceptions.ProfileNotExistsException:
        print(f"[ERROR] Profile @{username} does not exist", file=sys.stderr)
        return []
    except instaloader.exceptions.LoginRequiredException:
        print(f"[ERROR] Login required. Run: instaloader --login=YOUR_USERNAME", file=sys.stderr)
        return []
    except instaloader.exceptions.ConnectionException as e:
        if "401 Unauthorized" in str(e) or "Please wait" in str(e):
            print(f"[ERROR] Rate Limit/Soft Ban: Instagram blocked the request. Try again later or refresh browser cookies.", file=sys.stderr)
        else:
            print(f"[ERROR] Connection failed: {e}", file=sys.stderr)
        return []
    except Exception as e:
        error_str = str(e)
        if "401 Unauthorized" in error_str or "Please wait" in error_str:
            print(f"[ERROR] Rate Limit/Soft Ban: Instagram blocked the request.", file=sys.stderr)
        else:
            print(f"[ERROR] {type(e).__name__}: {e}", file=sys.stderr)
        return []

def main():
    parser = argparse.ArgumentParser(
        description='Fetch Instagram followings list',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    python ig_followings.py esc.yudaa
    python ig_followings.py esc.yudaa --limit 100
    python ig_followings.py esc.yudaa --session session-myuser
    
First-time setup:
    instaloader --login=YOUR_USERNAME
    (This saves session to ~/.config/instaloader/)
"""
    )
    parser.add_argument('username', help='Instagram username to get followings from')
    parser.add_argument('--session', '-s', help='Path to session file')
    parser.add_argument('--cookies', '-c', help='Path to cookies.txt')
    parser.add_argument('--limit', '-l', type=int, default=0, help='Limit number of results (0=all)')
    parser.add_argument('--delay', '-d', type=float, default=0.0, help='Delay between requests (seconds)')
    parser.add_argument('--json', '-j', action='store_true', help='Output as JSON array')
    
    args = parser.parse_args()
    
    followings = get_followings(args.username, args.session, args.cookies, args.limit, args.delay)
    
    if args.json or not sys.stdout.isatty():
        # JSON output for piping
        print(json.dumps(followings))
    else:
        # Human-readable output
        for user in followings:
            print(user)

if __name__ == '__main__':
    main()
