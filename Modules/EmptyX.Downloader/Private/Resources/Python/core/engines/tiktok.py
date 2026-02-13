"""
TikTok Engine - EmptyX.Downloader (Titanium Core)
The unified TikTok download engine orchestrating Scout, Harvester, and TitaniumDome.

Architecture:
1. TikTokScout (scout.py): Playwright-based profile discovery
2. CobaltHarvester (harvester.py): Cobalt API downloads with yt-dlp fallback  
3. TitaniumDome (safety.py): Safety protocols for captcha/rate limit handling

Usage:
    engine = TikTokEngine()
    engine.download_profile("@username")  # New Titanium Core method
    engine.download("https://tiktok.com/...")  # Legacy single-video method
"""
import os
from typing import Dict, Any, Optional, List
from ..config import config
from ..history import history
from ..safety import TitaniumDome


class TikTokEngine:
    """
    Titanium Core TikTok Engine.
    
    Supports two modes:
    1. Profile Mode (Titanium Core): Scout → Harvester → TitaniumDome
    2. Single URL Mode (Legacy): Direct yt-dlp for single video URLs
    """
    
    def __init__(self):
        self.dome = None  # Lazy-loaded TitaniumDome
        self._scout = None
        self._harvester = None
    
    def _get_output_dir(self, output_dir: Optional[str] = None) -> str:
        """Get the output directory for downloads."""
        if output_dir:
            return output_dir
        return config.get('TikTokPath', config.get('DefaultPath', os.path.expanduser('~/Downloads/EmptyX/TikTok')))
    
    def _get_cookie_path(self) -> Optional[str]:
        """Get the cookie file path if configured."""
        cookie_path = config.get('TikTokCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            return cookie_path
        return None
    
    def _init_titanium_core(self, output_dir: str):
        """Initialize Titanium Core components."""
        if not self.dome:
            self.dome = TitaniumDome(
                health_check_interval=25,
                enable_sleep_mode=True,
                enable_breaks=True,
                scout_delay=(30, 90),
                harvest_delay=(3, 8)
            )
        
        if not self._scout:
            from ..scout import TikTokScout
            self._scout = TikTokScout(
                headless=True,
                max_videos=100,
                scroll_delay=(2.0, 5.0),
                cookie_path=self._get_cookie_path()
            )
        
        if not self._harvester:
            from ..harvester import CobaltHarvester
            cobalt_api = config.get('CobaltAPI', None)
            self._harvester = CobaltHarvester(
                output_dir=output_dir,
                cobalt_api=cobalt_api,
                max_retries=3,
                concurrent_downloads=3,
                enable_fallback=True
            )
    
    def download_profile(
        self,
        username: str,
        output_dir: Optional[str] = None,
        max_videos: int = 50,
        headless: bool = True
    ) -> Dict[str, Any]:
        """
        Download videos from a TikTok profile using Titanium Core.
        
        This is the new, safe method that uses:
        - Playwright for discovery (bypasses captchas)
        - Cobalt for downloads (watermark-free)
        - TitaniumDome for safety (rate limits, breaks)
        
        Args:
            username: TikTok username (with or without @).
            output_dir: Output directory for downloads.
            max_videos: Maximum videos to download.
            headless: Run browser invisibly.
        
        Returns:
            Dict with 'success', 'downloaded', 'failed', 'stats'.
        """
        output_dir = self._get_output_dir(output_dir)
        os.makedirs(output_dir, exist_ok=True)
        
        print(f"[TikTok-TitaniumCore] Initializing for @{username.lstrip('@')}...")
        
        # Initialize components
        self._init_titanium_core(output_dir)
        
        # Update scout settings
        self._scout.headless = headless
        self._scout.max_videos = max_videos
        
        # Check if safe to proceed
        if not self.dome.can_proceed():
            return {
                'success': False,
                'error': 'TitaniumDome blocked (cooldown or unhealthy)',
                'stats': self.dome.get_status()
            }
        
        # Phase 1: Scout
        print("[TikTok-TitaniumCore] Phase 1: Scouting profile...")
        self.dome.pre_scout_delay()
        
        try:
            videos = self._scout.scout_sync(username)
        except Exception as e:
            # Check if captcha was hit
            self.dome.report_captcha()
            return {
                'success': False,
                'error': f'Scout failed: {e}',
                'stats': self.dome.get_status()
            }
        
        if not videos:
            return {
                'success': False,
                'error': 'No videos found or profile not accessible',
                'stats': self.dome.get_status()
            }
        
        print(f"[TikTok-TitaniumCore] Phase 2: Harvesting {len(videos)} videos...")
        
        # Phase 2: Harvest
        downloaded = []
        failed = []
        
        video_dicts = [
            {'url': v.url, 'video_id': v.video_id, 'author': v.author}
            for v in videos
        ]
        
        for v in video_dicts:
            if not self.dome.pre_harvest_check():
                print("[TikTok-TitaniumCore] Safety triggered. Stopping harvest.")
                break
            
            result = self._harvester.harvest_single(v['url'], v['video_id'], v['author'])
            
            if result.success:
                downloaded.append({
                    'video_id': result.video_id,
                    'file_path': result.file_path,
                    'method': result.method
                })
                
                # Record to history
                history.add({
                    "VideoId": result.video_id,
                    "Title": result.video_id,
                    "Channel": v['author'],
                    "Platform": "TikTok",
                    "Path": result.file_path
                })
            else:
                failed.append({
                    'video_id': result.video_id,
                    'error': result.error
                })
            
            if not self.dome.post_harvest_check(result):
                print("[TikTok-TitaniumCore] Post-harvest safety triggered. Stopping.")
                break
        
        return {
            'success': True,
            'downloaded': len(downloaded),
            'failed': len(failed),
            'details': {
                'downloaded': downloaded,
                'failed': failed
            },
            'stats': self.dome.get_status()
        }
    
    def download(self, url: str, output_dir: Optional[str] = None) -> Optional[str]:
        """
        Legacy single-video download method.
        
        Uses yt-dlp directly for single video URLs (faster for known URLs).
        For profile URLs, automatically delegates to download_profile().
        
        Args:
            url: TikTok video or profile URL.
            output_dir: Output directory.
        
        Returns:
            Title of downloaded video, or None on failure.
        """
        import yt_dlp
        
        # Detect profile URLs and delegate
        if '/@' in url and '/video/' not in url and '/photo/' not in url:
            username = url.split('/@')[1].split('/')[0].split('?')[0]
            result = self.download_profile(username, output_dir)
            if result.get('success'):
                return f"Downloaded {result.get('downloaded')} videos from @{username}"
            return None
        
        # Single video: use yt-dlp directly
        opts: Dict[str, Any] = {
            'quiet': True,
            'no_warnings': True,
            'noprogress': False,
            'format': 'bestvideo+bestaudio/best',
            'noplaylist': True,
        }
        
        cookie_path = self._get_cookie_path()
        if cookie_path:
            opts['cookiefile'] = cookie_path
        
        output_dir = self._get_output_dir(output_dir)
        opts['outtmpl'] = os.path.join(output_dir, '%(uploader)s', '%(title)s.%(ext)s')
        
        try:
            with yt_dlp.YoutubeDL(opts) as ydl:
                info = ydl.extract_info(url, download=True)
                
                history.add({
                    "VideoId": info.get('id'),
                    "Title": info.get('title'),
                    "Channel": info.get('uploader'),
                    "Platform": "TikTok",
                    "Path": ydl.prepare_filename(info)
                })
                
                return info.get('title')
        except Exception as e:
            print(f"[TikTok] Error: {e}")
            return None


# Module-level singleton
tiktok_engine = TikTokEngine()
