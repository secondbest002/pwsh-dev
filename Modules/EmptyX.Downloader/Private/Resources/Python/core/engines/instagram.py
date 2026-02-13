"""
Instagram Engine - EmptyX.Downloader
Uses gallery-dl for robust media downloading with the Iron Dome safety protocol.

Safety Pillars:
1. Shadow Sentinel - Health check / Dead Man's Switch
2. Circadian Rhythms - Human-like sleep patterns  
3. Digital Twin - Static fingerprint (via gallery-dl.conf)
4. Ghost Protocol - Session isolation (discovery vs download)
"""
import subprocess
import os
import sys
from typing import Optional, List
from pathlib import Path

from ..config import config
from ..history import history
from ..safety import IronDome, ShadowSentinel, CircadianRhythm

# Graceful fallback for instaloader (optional dependency for Ghost Protocol)
try:
    import instaloader
    INSTALOADER_AVAILABLE = True
except ImportError:
    INSTALOADER_AVAILABLE = False


class InstagramEngine:
    """
    Instagram download engine with Iron Dome safety protocol.
    
    Features:
    - SOTA safety pacing via gallery-dl
    - Health monitoring (Shadow Sentinel)
    - Human-like timing (Circadian Rhythms)
    - Static fingerprinting (Digital Twin via config)
    """
    
    def __init__(self):
        self.bin = "gallery-dl"
        self.config_path = Path(__file__).parent.parent.parent / "gallery-dl.conf"
        self.iron_dome: Optional[IronDome] = None
        
    def _init_safety(
        self, 
        enable_iron_dome: bool = True,
        enable_sleep: bool = True,
        enable_breaks: bool = True,
        health_interval: int = 50
    ) -> Optional[IronDome]:
        """Initialize the Iron Dome safety system."""
        if not enable_iron_dome:
            return None
            
        return IronDome(
            health_check_interval=health_interval,
            enable_sleep_mode=enable_sleep,
            enable_breaks=enable_breaks,
            sleep_start=1,  # 1 AM
            sleep_end=7     # 7 AM
        )
    
    def download(
        self, 
        url: str, 
        output_dir: Optional[str] = None, 
        smart_update: bool = False, 
        content_type: str = "posts",
        safe_mode: bool = True,
        iron_dome: bool = True,
        enable_sleep: bool = True,
        enable_breaks: bool = True
    ) -> bool:
        """
        Download Instagram content using gallery-dl with Iron Dome protection.
        
        Args:
            url: Instagram URL (post, profile, story, etc.)
            output_dir: Output directory for downloads
            smart_update: If True, only fetch latest 20 items
            content_type: Type of content (posts, stories, highlights, tagged, reels)
            safe_mode: If True, enable SOTA anti-ban pacing
            iron_dome: If True, enable full Iron Dome safety protocol
            enable_sleep: If True, pause during sleep hours (01:00-07:00)
            enable_breaks: If True, take coffee breaks every 4 hours
        
        Returns:
            bool: True if download succeeded
        """
        # Initialize Iron Dome if enabled
        if iron_dome and safe_mode:
            self.iron_dome = self._init_safety(
                enable_iron_dome=True,
                enable_sleep=enable_sleep,
                enable_breaks=enable_breaks
            )
            print("[Instagram] 🛡️ Iron Dome safety protocol ACTIVE")
        else:
            self.iron_dome = None
        
        # Pre-download safety check (handles sleep/breaks)
        if self.iron_dome:
            if not self.iron_dome.pre_download_check():
                print("[Instagram] ⛔ Safety check failed. Aborting.")
                return False
        
        # Handle Content Type URL modifications for Profile URLs
        url = self._modify_url_for_content_type(url, content_type)
        
        # Build command arguments
        args = self._build_args(url, output_dir, smart_update, safe_mode)
        
        # Execute gallery-dl
        try:
            print(f"[Instagram] Downloading ({content_type}): {url}")
            result = subprocess.run(args, capture_output=True, text=True, check=True)
            
            # Post-download safety check (health monitoring)
            if self.iron_dome:
                if not self.iron_dome.post_download_check():
                    print("[Instagram] ⚠️ Health check triggered abort. Stopping for safety.")
                    return False
            
            # Record to download history
            history.add({
                "Url": url,
                "Platform": "Instagram",
                "ContentType": content_type,
                "SafeMode": safe_mode,
                "IronDome": iron_dome
            })
            
            print(f"[Instagram] ✅ Download complete")
            return True
            
        except subprocess.CalledProcessError as e:
            print(f"[Instagram] ❌ Error: {e.stderr}")
            return False
        except FileNotFoundError:
            print(f"[Instagram] ❌ Error: gallery-dl not found. Install with: pip install gallery-dl")
            return False
    
    def download_batch(
        self,
        urls: List[str],
        output_dir: Optional[str] = None,
        smart_update: bool = False,
        content_type: str = "posts",
        safe_mode: bool = True,
        iron_dome: bool = True
    ) -> dict:
        """
        Download multiple URLs with full Iron Dome protection.
        
        This method is designed for long-running operations (hours/days).
        It properly handles health checks, sleep cycles, and breaks.
        
        Returns:
            dict: {success: int, failed: int, aborted: bool}
        """
        results = {"success": 0, "failed": 0, "aborted": False}
        
        # Initialize Iron Dome for batch operations
        if iron_dome and safe_mode:
            self.iron_dome = self._init_safety(enable_iron_dome=True)
            print(f"[Instagram] 🛡️ Iron Dome ACTIVE for batch of {len(urls)} URLs")
        
        for i, url in enumerate(urls, 1):
            print(f"\n[Instagram] Processing {i}/{len(urls)}")
            
            # Pre-check (sleep/breaks)
            if self.iron_dome and not self.iron_dome.pre_download_check():
                print("[Instagram] ⛔ Pre-check failed. Aborting batch.")
                results["aborted"] = True
                break
            
            # Download
            success = self._download_single(url, output_dir, smart_update, content_type, safe_mode)
            
            if success:
                results["success"] += 1
            else:
                results["failed"] += 1
            
            # Post-check (health)
            if self.iron_dome and not self.iron_dome.post_download_check():
                print("[Instagram] ⚠️ Health check triggered abort.")
                results["aborted"] = True
                break
        
        # Print summary
        if self.iron_dome:
            status = self.iron_dome.get_status()
            print(f"\n[Instagram] 📊 Batch Summary:")
            print(f"  - Success: {results['success']}")
            print(f"  - Failed: {results['failed']}")
            print(f"  - Session Duration: {status['session_duration']}")
            print(f"  - Health Status: {status['health_status']}")
        
        return results
    
    def _download_single(
        self,
        url: str,
        output_dir: Optional[str],
        smart_update: bool,
        content_type: str,
        safe_mode: bool
    ) -> bool:
        """Internal single download without Iron Dome checks (used by batch)."""
        url = self._modify_url_for_content_type(url, content_type)
        args = self._build_args(url, output_dir, smart_update, safe_mode)
        
        try:
            subprocess.run(args, capture_output=True, text=True, check=True)
            return True
        except (subprocess.CalledProcessError, FileNotFoundError):
            return False
    
    def _modify_url_for_content_type(self, url: str, content_type: str) -> str:
        """Modify profile URL to target specific content types."""
        if "instagram.com/" in url and len(url.strip('/').split('/')) <= 4:
            suffix_map = {
                "stories": "/stories/",
                "highlights": "/highlights/",
                "tagged": "/tagged/",
                "reels": "/reels/"
            }
            if content_type in suffix_map:
                url = url.rstrip('/') + suffix_map[content_type]
        return url
    
    def _build_args(
        self,
        url: str,
        output_dir: Optional[str],
        smart_update: bool,
        safe_mode: bool
    ) -> List[str]:
        """Build gallery-dl command arguments."""
        args = [self.bin]
        
        # Use our custom config if it exists
        if self.config_path.exists():
            args.extend(["--config", str(self.config_path)])
        
        # Output Directory
        if not output_dir:
            output_dir = config.get('InstagramPath', config.get('DefaultPath', '.'))
        args.extend(["--directory", output_dir])
        
        # Cookies (Browser session for authentication)
        cookie_path = config.get('InstagramCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            args.extend(["--cookies", cookie_path])
        
        # Smart Update (Limit range to latest N items)
        if smart_update:
            args.extend(["--range", "1-20"])
        
        # SOTA Safety Pacing (if config not applied)
        if safe_mode and not self.config_path.exists():
            args.extend(["--sleep", "5-15"])
            args.extend(["--sleep-request", "5-10"])
            args.extend(["--sleep-429", "120"])
        
        args.append(url)
        return args


# Module-level singleton
instagram_engine = InstagramEngine()
