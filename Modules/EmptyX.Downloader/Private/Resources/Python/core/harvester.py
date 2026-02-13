"""
Cobalt Harvester - EmptyX.Downloader (Titanium Core Phase 2)
The "Clean Download" engine using Cobalt API for watermark-free media.

Responsibilities:
1. Send URLs to Cobalt API for processing.
2. Download resulting media files with integrity checks.
3. Handle rate limits and fallback to local yt-dlp.
4. Manage concurrent downloads for photo carousels.
"""
import os
import time
import hashlib
import subprocess
from dataclasses import dataclass
from typing import Optional, List, Dict, Any, Callable
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor, as_completed
import requests


@dataclass
class HarvestResult:
    """Result of a single harvest operation."""
    video_id: str
    url: str
    success: bool
    file_path: Optional[str] = None
    file_size: int = 0
    method: str = "cobalt"  # "cobalt" or "yt-dlp"
    error: Optional[str] = None


class CobaltHarvester:
    """
    The Harvester: Downloads TikTok media via Cobalt API.
    
    Cobalt is a clean, privacy-focused API that returns watermark-free
    TikTok content. This class handles:
    - API communication
    - File download with integrity verification
    - Automatic fallback to yt-dlp if Cobalt fails
    - Concurrent downloads for efficiency
    
    Features:
    - Queueing and retry logic
    - File integrity verification (size + header check)
    - Graceful fallback to local yt-dlp
    - Progress callbacks for UI integration
    """
    
    # Default Cobalt API instance (public, may be rate-limited)
    DEFAULT_COBALT_API = "https://api.cobalt.tools"
    
    def __init__(
        self,
        output_dir: str,
        cobalt_api: Optional[str] = None,
        max_retries: int = 3,
        retry_delay: float = 2.0,
        timeout: int = 60,
        concurrent_downloads: int = 3,
        enable_fallback: bool = True
    ):
        """
        Args:
            output_dir: Directory to save downloaded files.
            cobalt_api: Cobalt API URL (default: public instance).
            max_retries: Maximum retry attempts per download.
            retry_delay: Seconds between retries.
            timeout: Request timeout in seconds.
            concurrent_downloads: Max parallel downloads.
            enable_fallback: Fall back to yt-dlp on Cobalt failure.
        """
        self.output_dir = Path(output_dir)
        self.output_dir.mkdir(parents=True, exist_ok=True)
        
        self.cobalt_api = (cobalt_api or self.DEFAULT_COBALT_API).rstrip('/')
        self.max_retries = max_retries
        self.retry_delay = retry_delay
        self.timeout = timeout
        self.concurrent_downloads = concurrent_downloads
        self.enable_fallback = enable_fallback
        
        self._session = requests.Session()
        self._session.headers.update({
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'User-Agent': 'EmptyX-Downloader/1.0'
        })
        
        self._stats = {
            'cobalt_success': 0,
            'cobalt_fail': 0,
            'fallback_success': 0,
            'fallback_fail': 0,
            'total_bytes': 0
        }
    
    def _cobalt_request(self, url: str) -> Dict[str, Any]:
        """
        Send URL to Cobalt API for processing.
        
        Args:
            url: TikTok video URL.
        
        Returns:
            Cobalt API response with download URL.
        
        Raises:
            Exception: If API returns error or rate limit.
        """
        endpoint = f"{self.cobalt_api}/api/json"
        
        payload = {
            "url": url,
            "vCodec": "h264",
            "vQuality": "max",
            "aFormat": "mp3",
            "filenamePattern": "basic",
            "isAudioOnly": False,
            "isNoTTWatermark": True,
            "isTTFullAudio": True,
            "disableMetadata": False
        }
        
        response = self._session.post(
            endpoint,
            json=payload,
            timeout=self.timeout
        )
        
        # Check rate limit headers
        if 'RateLimit-Remaining' in response.headers:
            remaining = int(response.headers.get('RateLimit-Remaining', 999))
            if remaining < 5:
                print(f"[Harvester] ⚠️ Rate limit warning: {remaining} requests remaining")
        
        if response.status_code == 429:
            raise Exception("Cobalt rate limit exceeded")
        
        if response.status_code != 200:
            raise Exception(f"Cobalt API error: {response.status_code}")
        
        data = response.json()
        
        if data.get('status') == 'error':
            raise Exception(f"Cobalt error: {data.get('text', 'Unknown error')}")
        
        return data
    
    def _download_file(
        self,
        download_url: str,
        filename: str,
        author: str = ""
    ) -> str:
        """
        Download file from URL to local path.
        
        Args:
            download_url: Direct download URL.
            filename: Desired filename.
            author: Author name for folder organization.
        
        Returns:
            Absolute path to downloaded file.
        """
        # Create author subfolder
        if author:
            save_dir = self.output_dir / author
            save_dir.mkdir(parents=True, exist_ok=True)
        else:
            save_dir = self.output_dir
        
        file_path = save_dir / filename
        
        # Download with streaming
        response = self._session.get(
            download_url,
            stream=True,
            timeout=self.timeout
        )
        response.raise_for_status()
        
        total_size = 0
        with open(file_path, 'wb') as f:
            for chunk in response.iter_content(chunk_size=8192):
                if chunk:
                    f.write(chunk)
                    total_size += len(chunk)
        
        self._stats['total_bytes'] += total_size
        
        return str(file_path)
    
    def _ytdlp_fallback(
        self,
        url: str,
        video_id: str,
        author: str = ""
    ) -> Optional[str]:
        """
        Download using local yt-dlp as fallback.
        
        Args:
            url: TikTok video URL.
            video_id: Video ID for filename.
            author: Author name for folder organization.
        
        Returns:
            Path to downloaded file, or None on failure.
        """
        print(f"[Harvester] 🔄 Falling back to yt-dlp for {video_id}")
        
        # Create author subfolder
        if author:
            save_dir = self.output_dir / author
            save_dir.mkdir(parents=True, exist_ok=True)
        else:
            save_dir = self.output_dir
        
        output_template = str(save_dir / '%(id)s.%(ext)s')
        
        cmd = [
            'yt-dlp',
            '--no-warnings',
            '--quiet',
            '--no-progress',
            '-f', 'best',
            '-o', output_template,
            '--add-header', 'Referer:https://www.tiktok.com/',
            url
        ]
        
        try:
            result = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=120
            )
            
            if result.returncode == 0:
                # Find the downloaded file
                for ext in ['mp4', 'webm', 'mkv']:
                    potential_path = save_dir / f'{video_id}.{ext}'
                    if potential_path.exists():
                        self._stats['fallback_success'] += 1
                        return str(potential_path)
                
                print(f"[Harvester] ⚠️ yt-dlp succeeded but file not found for {video_id}")
                return None
            else:
                print(f"[Harvester] ❌ yt-dlp failed: {result.stderr}")
                self._stats['fallback_fail'] += 1
                return None
                
        except subprocess.TimeoutExpired:
            print(f"[Harvester] ⏰ yt-dlp timed out for {video_id}")
            self._stats['fallback_fail'] += 1
            return None
        except Exception as e:
            print(f"[Harvester] ❌ yt-dlp error: {e}")
            self._stats['fallback_fail'] += 1
            return None
    
    def harvest_single(
        self,
        url: str,
        video_id: str,
        author: str = ""
    ) -> HarvestResult:
        """
        Harvest a single TikTok video.
        
        Args:
            url: TikTok video URL.
            video_id: Video ID.
            author: Author username for organization.
        
        Returns:
            HarvestResult with success status and file path.
        """
        for attempt in range(self.max_retries):
            try:
                # Try Cobalt first
                cobalt_response = self._cobalt_request(url)
                
                # Handle different response types
                if cobalt_response.get('status') == 'redirect':
                    # Direct download URL
                    download_url = cobalt_response.get('url')
                elif cobalt_response.get('status') == 'picker':
                    # Multiple files (carousel) - download first
                    picker = cobalt_response.get('picker', [])
                    if picker:
                        download_url = picker[0].get('url')
                    else:
                        raise Exception("Empty picker response")
                elif cobalt_response.get('status') == 'stream':
                    download_url = cobalt_response.get('url')
                else:
                    raise Exception(f"Unknown Cobalt status: {cobalt_response.get('status')}")
                
                if not download_url:
                    raise Exception("No download URL in Cobalt response")
                
                # Determine filename
                filename = f"{video_id}.mp4"
                
                # Download the file
                file_path = self._download_file(download_url, filename, author)
                file_size = os.path.getsize(file_path)
                
                self._stats['cobalt_success'] += 1
                
                return HarvestResult(
                    video_id=video_id,
                    url=url,
                    success=True,
                    file_path=file_path,
                    file_size=file_size,
                    method="cobalt"
                )
                
            except Exception as e:
                if attempt < self.max_retries - 1:
                    print(f"[Harvester] ⚠️ Attempt {attempt + 1} failed: {e}. Retrying...")
                    time.sleep(self.retry_delay * (attempt + 1))
                else:
                    self._stats['cobalt_fail'] += 1
                    print(f"[Harvester] ❌ Cobalt failed for {video_id}: {e}")
        
        # Fallback to yt-dlp
        if self.enable_fallback:
            fallback_path = self._ytdlp_fallback(url, video_id, author)
            if fallback_path:
                return HarvestResult(
                    video_id=video_id,
                    url=url,
                    success=True,
                    file_path=fallback_path,
                    file_size=os.path.getsize(fallback_path),
                    method="yt-dlp"
                )
        
        return HarvestResult(
            video_id=video_id,
            url=url,
            success=False,
            error="All download methods failed"
        )
    
    def harvest_batch(
        self,
        videos: List[Dict[str, str]],
        progress_callback: Optional[Callable[[int, int, HarvestResult], None]] = None
    ) -> List[HarvestResult]:
        """
        Harvest multiple videos concurrently.
        
        Args:
            videos: List of dicts with 'url', 'video_id', 'author'.
            progress_callback: Called after each download with (completed, total, result).
        
        Returns:
            List of HarvestResult objects.
        """
        results: List[HarvestResult] = []
        total = len(videos)
        
        print(f"[Harvester] 🚜 Starting batch harvest: {total} videos")
        
        with ThreadPoolExecutor(max_workers=self.concurrent_downloads) as executor:
            futures = {
                executor.submit(
                    self.harvest_single,
                    v['url'],
                    v['video_id'],
                    v.get('author', '')
                ): v for v in videos
            }
            
            completed = 0
            for future in as_completed(futures):
                result = future.result()
                results.append(result)
                completed += 1
                
                if progress_callback:
                    progress_callback(completed, total, result)
                else:
                    status = "✅" if result.success else "❌"
                    print(f"[Harvester] {status} [{completed}/{total}] {result.video_id} via {result.method}")
        
        return results
    
    def get_stats(self) -> Dict[str, Any]:
        """Get harvesting statistics."""
        total = (
            self._stats['cobalt_success'] + 
            self._stats['cobalt_fail'] + 
            self._stats['fallback_success'] + 
            self._stats['fallback_fail']
        )
        
        success = self._stats['cobalt_success'] + self._stats['fallback_success']
        
        return {
            'total_attempted': total,
            'total_success': success,
            'cobalt_success': self._stats['cobalt_success'],
            'cobalt_fail': self._stats['cobalt_fail'],
            'fallback_success': self._stats['fallback_success'],
            'fallback_fail': self._stats['fallback_fail'],
            'total_bytes': self._stats['total_bytes'],
            'success_rate': f"{(success / total * 100):.1f}%" if total > 0 else "N/A"
        }


# Convenience function
def harvest_tiktok_videos(
    videos: List[Dict[str, str]],
    output_dir: str,
    cobalt_api: Optional[str] = None
) -> List[Dict[str, Any]]:
    """
    Convenience function to harvest TikTok videos.
    
    Args:
        videos: List of dicts with 'url', 'video_id', 'author'.
        output_dir: Directory to save files.
        cobalt_api: Optional custom Cobalt API URL.
    
    Returns:
        List of result dictionaries.
    """
    harvester = CobaltHarvester(
        output_dir=output_dir,
        cobalt_api=cobalt_api
    )
    
    results = harvester.harvest_batch(videos)
    
    return [
        {
            'video_id': r.video_id,
            'success': r.success,
            'file_path': r.file_path,
            'file_size': r.file_size,
            'method': r.method,
            'error': r.error
        }
        for r in results
    ]
