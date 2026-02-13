"""
TikTok Scout - EmptyX.Downloader (Titanium Core Phase 1)
The "Heavy Discovery" engine using Playwright with stealth capabilities.

Responsibilities:
1. Launch headless Chromium with stealth plugins.
2. Navigate to TikTok profiles and scroll to collect video URLs.
3. Handle "Slide to Verify" via behavioral mimicry or user intervention.
4. Return structured list of video metadata for the Harvester.
"""
import asyncio
import random
import re
from dataclasses import dataclass, field
from typing import List, Optional, Dict, Any
from datetime import datetime


@dataclass
class VideoInfo:
    """Represents a discovered TikTok video."""
    video_id: str
    url: str
    author: str = ""
    description: str = ""
    discovered_at: str = field(default_factory=lambda: datetime.now().isoformat())


class TikTokScout:
    """
    The Scout: Headless browser-based TikTok profile discovery engine.
    
    Uses Playwright with stealth patches to navigate profiles,
    scroll through content, and extract video URLs while evading
    detection.
    
    Features:
    - Human-like scrolling patterns (Gaussian delays)
    - Captcha detection and graceful abort
    - Configurable depth (number of videos to discover)
    - Session persistence via cookies
    """
    
    TIKTOK_BASE = "https://www.tiktok.com"
    VIDEO_URL_PATTERN = re.compile(r'/video/(\d+)')
    PHOTO_URL_PATTERN = re.compile(r'/photo/(\d+)')
    
    def __init__(
        self,
        headless: bool = True,
        max_videos: int = 50,
        scroll_delay: tuple = (2.0, 5.0),
        cookie_path: Optional[str] = None,
        timeout: int = 30000,
        proxy: Optional[str] = None
    ):
        """
        Args:
            headless: Run browser in headless mode (invisible).
            max_videos: Maximum number of videos to discover per profile.
            scroll_delay: (min, max) seconds between scroll actions.
            cookie_path: Path to cookies file for authenticated sessions.
            timeout: Default timeout in milliseconds for page operations.
            proxy: Proxy string (http://user:pass@host:port) for context rotation.
        """
        self.headless = headless
        self.max_videos = max_videos
        self.scroll_delay = scroll_delay
        self.cookie_path = cookie_path
        self.timeout = timeout
        self.proxy = proxy
        self.browser = None
        self.context = None
        self.page = None
        self._discovered_ids: set = set()
    
    async def _init_browser(self):
        """Initialize Playwright browser with stealth settings."""
        from playwright.async_api import async_playwright
        
        try:
            from playwright_stealth import stealth_async
            has_stealth = True
        except ImportError:
            has_stealth = False
            print("[Scout] ⚠️ playwright-stealth not installed. Running without stealth.")
        
        self._playwright = await async_playwright().start()
        
        # Launch Chromium with realistic viewport and user agent
        self.browser = await self._playwright.chromium.launch(
            headless=self.headless,
            args=[
                '--disable-blink-features=AutomationControlled',
                '--no-sandbox',
                '--disable-dev-shm-usage',
                '--disable-web-security',
            ]
        )
        
        # Configure Proxy if provided
        proxy_config = None
        if self.proxy:
            # Parse proxy string into Playwright format
            # Format: http://user:pass@host:port
            try:
                if '@' in self.proxy:
                    auth, server = self.proxy.split('@')
                    user, password = auth.replace('http://', '').replace('https://', '').split(':')
                    proxy_config = {
                        "server": f"http://{server}",
                        "username": user,
                        "password": password
                    }
                else:
                    proxy_config = {"server": self.proxy}
                print(f"[Scout] 🌍 Using Proxy: {proxy_config['server']}")
            except Exception as e:
                print(f"[Scout] ⚠️ Invalid proxy format: {e}. Running direct.")

        # Create context with mobile viewport (TikTok is mobile-first)
        self.context = await self.browser.new_context(
            viewport={'width': 430, 'height': 932},
            user_agent=(
                'Mozilla/5.0 (iPhone; CPU iPhone OS 17_1_2 like Mac OS X) '
                'AppleWebKit/605.1.15 (KHTML, like Gecko) '
                'Version/17.1.2 Mobile/15E148 Safari/604.1'
            ),
            locale='en-US',
            timezone_id='America/New_York',
            device_scale_factor=3,
            is_mobile=True,
            has_touch=True,
            proxy=proxy_config  # Inject Proxy context
        )
        
        # Load cookies if provided
        if self.cookie_path:
            await self._load_cookies()
        
        self.page = await self.context.new_page()
        
        # Apply stealth patches if available
        if has_stealth:
            await stealth_async(self.page)
        
        # Enable Network Interception
        self.page.on("response", self._handle_response)
        
        # Set default timeout
        self.page.set_default_timeout(self.timeout)
        
        print(f"[Scout] 🚀 Browser initialized (headless={self.headless})")
    
    async def _load_cookies(self):
        """Load cookies from Netscape format file."""
        import os
        if not self.cookie_path or not os.path.exists(self.cookie_path):
            print(f"[Scout] ⚠️ Cookie file not found: {self.cookie_path}")
            return
        
        cookies = []
        try:
            with open(self.cookie_path, 'r', encoding='utf-8') as f:
                for line in f:
                    if line.startswith('#') or not line.strip():
                        continue
                    parts = line.strip().split('\t')
                    if len(parts) >= 7:
                        cookies.append({
                            'name': parts[5],
                            'value': parts[6],
                            'domain': parts[0],
                            'path': parts[2],
                            'secure': parts[3].lower() == 'true',
                            'httpOnly': False,
                        })
            
            if cookies:
                await self.context.add_cookies(cookies)
                print(f"[Scout] 🍪 Loaded {len(cookies)} cookies")
        except Exception as e:
            print(f"[Scout] ⚠️ Failed to load cookies: {e}")
    
    async def _check_captcha(self) -> bool:
        """Check if a captcha/challenge is present."""
        captcha_indicators = [
            'text="Verify"',
            'text="slide"',
            '[id*="captcha"]',
            '[class*="captcha"]',
            'text="Are you human"',
        ]
        
        for indicator in captcha_indicators:
            try:
                element = await self.page.query_selector(indicator)
                if element:
                    print(f"[Scout] 🛑 CAPTCHA DETECTED: {indicator}")
                    return True
            except Exception:
                pass
        
        return False
    
    async def _random_sleep(self, multiplier: float = 1.0):
        """Sleep with Gaussian distribution for human-like behavior."""
        base = random.gauss(
            (self.scroll_delay[0] + self.scroll_delay[1]) / 2,
            (self.scroll_delay[1] - self.scroll_delay[0]) / 4
        )
        duration = max(self.scroll_delay[0], min(base * multiplier, self.scroll_delay[1] * 2))
        await asyncio.sleep(duration)
    
    async def _scroll_page(self):
        """Perform human-like scroll action."""
        # Random scroll distance (varying scroll lengths)
        scroll_distance = random.randint(300, 800)
        
        # Smooth scroll with varying speed
        await self.page.evaluate(f'''
            window.scrollBy({{
                top: {scroll_distance},
                behavior: 'smooth'
            }});
        ''')
        
        await self._random_sleep()
    
    async def _handle_response(self, response):
        """Intercept network responses to capture JSON data."""
        try:
            url = response.url
            if "item_list" in url or "/feed/" in url:
                if response.ok and "json" in response.headers.get("content-type", ""):
                    data = await response.json()
                    item_list = data.get("itemList", [])
                    print(f"[Scout] 🕸️ Intercepted JSON: Found {len(item_list)} items")
                    
                    for item in item_list:
                        try:
                            video_id = item.get("id")
                            if video_id and video_id not in self._discovered_ids:
                                self._discovered_ids.add(video_id)
                                # Construct URL manually since we have the ID
                                username = item.get("author", {}).get("uniqueId", "unknown")
                                full_url = f"{self.TIKTOK_BASE}/@{username}/video/{video_id}"
                                
                                # Add to discovered list (we need to track this differently than DOM extraction)
                                # For now, we'll let the DOM extractor run too, as redundancy.
                                # But in pure API mode, we would append to a list here.
                        except Exception:
                            pass
        except Exception:
            pass

    async def _extract_video_urls(self) -> List[VideoInfo]:
        """Extract video URLs from the current page state (DOM + Intercepted)."""
        # Note: In v2, we rely on both DOM and Network Interception. 
        # The Network Interception updates self._discovered_ids automatically.
        # This method primarily scrapes what's visible in DOM as backup.
        
        videos = []
        
        # Get all anchor elements that look like video links
        links = await self.page.query_selector_all('a[href*="/video/"], a[href*="/photo/"]')
        
        for link in links:
            try:
                href = await link.get_attribute('href')
                if not href:
                    continue
                
                # Extract video/photo ID
                video_match = self.VIDEO_URL_PATTERN.search(href)
                photo_match = self.PHOTO_URL_PATTERN.search(href)
                
                match = video_match or photo_match
                if match:
                    video_id = match.group(1)
                    
                    # Skip duplicates
                    if video_id in self._discovered_ids:
                        continue
                    
                    self._discovered_ids.add(video_id)
                    
                    # Normalize URL
                    if href.startswith('/'):
                        full_url = f"{self.TIKTOK_BASE}{href}"
                    else:
                        full_url = href
                    
                    videos.append(VideoInfo(
                        video_id=video_id,
                        url=full_url
                    ))
            except Exception:
                continue
        
        return videos
    
    async def scout_profile(self, username: str) -> List[VideoInfo]:
        """
        Scout a TikTok profile and discover video URLs.
        
        Args:
            username: TikTok username (with or without @).
        
        Returns:
            List of discovered VideoInfo objects.
        """
        if not self.browser:
            await self._init_browser()
        
        # Normalize username
        username = username.lstrip('@')
        profile_url = f"{self.TIKTOK_BASE}/@{username}"
        
        print(f"[Scout] 🔍 Scouting profile: @{username}")
        
        try:
            # Navigate to profile
            await self.page.goto(profile_url, wait_until='networkidle')
            await self._random_sleep(0.5)
            
            # Check for captcha
            if await self._check_captcha():
                print("[Scout] ⛔ Captcha detected. Aborting scout mission.")
                return []
            
            # Check for profile not found
            page_content = await self.page.content()
            if "Couldn't find this account" in page_content or "This account is private" in page_content:
                print(f"[Scout] ⚠️ Profile not found or is private: @{username}")
                return []
            
            discovered: List[VideoInfo] = []
            scroll_attempts = 0
            max_scroll_attempts = 100  # Safety limit
            last_count = 0
            stale_count = 0
            
            print(f"[Scout] 📜 Scrolling to discover up to {self.max_videos} videos...")
            
            while len(discovered) < self.max_videos and scroll_attempts < max_scroll_attempts:
                # Extract current videos
                new_videos = await self._extract_video_urls()
                discovered.extend(new_videos)
                
                # Check for captcha during scroll
                if await self._check_captcha():
                    print("[Scout] ⛔ Captcha appeared during scroll. Returning partial results.")
                    break
                
                # Detect stale scrolling (no new content)
                if len(discovered) == last_count:
                    stale_count += 1
                    if stale_count >= 5:
                        print(f"[Scout] 📭 No new content after {stale_count} scrolls. End of profile.")
                        break
                else:
                    stale_count = 0
                    last_count = len(discovered)
                
                # Progress report
                if scroll_attempts % 5 == 0 and scroll_attempts > 0:
                    print(f"[Scout] 📊 Progress: {len(discovered)}/{self.max_videos} videos found")
                
                await self._scroll_page()
                scroll_attempts += 1
            
            # Set author for all discovered videos
            for video in discovered:
                video.author = username
            
            print(f"[Scout] ✅ Scout complete: {len(discovered)} videos discovered from @{username}")
            return discovered[:self.max_videos]
            
        except Exception as e:
            print(f"[Scout] ❌ Error during scouting: {e}")
            return []
    
    async def close(self):
        """Clean up browser resources."""
        if self.browser:
            await self.browser.close()
            await self._playwright.stop()
            print("[Scout] 🔒 Browser closed")
    
    def scout_sync(self, username: str) -> List[VideoInfo]:
        """
        Synchronous wrapper for scout_profile.
        
        Args:
            username: TikTok username.
        
        Returns:
            List of discovered VideoInfo objects.
        """
        async def _run():
            try:
                result = await self.scout_profile(username)
                return result
            finally:
                await self.close()
        
        return asyncio.run(_run())


# Module-level convenience function
def scout_tiktok_profile(
    username: str,
    max_videos: int = 50,
    headless: bool = True,
    cookie_path: Optional[str] = None,
    proxy: Optional[str] = None
) -> List[Dict[str, Any]]:
    """
    Convenience function to scout a TikTok profile.
    
    Args:
        username: TikTok username.
        max_videos: Maximum videos to discover.
        headless: Run browser invisibly.
        cookie_path: Path to cookies file.
        proxy: Proxy string.
    
    Returns:
        List of video dictionaries with 'video_id', 'url', 'author'.
    """
    scout = TikTokScout(
        headless=headless,
        max_videos=max_videos,
        cookie_path=cookie_path,
        proxy=proxy
    )
    
    videos = scout.scout_sync(username)
    
    return [
        {
            'video_id': v.video_id,
            'url': v.url,
            'author': v.author,
            'description': v.description,
            'discovered_at': v.discovered_at
        }
        for v in videos
    ]
