import yt_dlp
import os
from typing import Dict, Any, Optional
from ..config import config
from ..history import history

class YouTubeEngine:
    def __init__(self):
        self.quality_map = {
            "best": "bestvideo+bestaudio/best",
            "2160p": "bestvideo[height<=2160]+bestaudio/best",
            "1440p": "bestvideo[height<=1440]+bestaudio/best",
            "1080p": "bestvideo[height<=1080]+bestaudio/best",
            "720p": "bestvideo[height<=720]+bestaudio/best",
            "480p": "bestvideo[height<=480]+bestaudio/best",
            "360p": "bestvideo[height<=360]+bestaudio/best"
        }

    def download(self, url: str, quality: str = "best", audio_only: bool = False, output_dir: Optional[str] = None):
        format_spec = self.quality_map.get(quality, self.quality_map["best"])
        
        if audio_only:
            format_spec = "bestaudio/best"
            
        opts: Dict[str, Any] = {
            'format': format_spec,
            'quiet': True,
            'no_warnings': True,
            'noprogress': True, # We'll handle progress via hooks if needed later
        }

        # Cookies
        cookie_path = config.get('YouTubeCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            opts['cookiefile'] = cookie_path

        # Output
        if not output_dir:
            output_dir = config.get('YouTubePath', config.get('DefaultPath', '.'))
        
        opts['outtmpl'] = os.path.join(output_dir, '%(title)s.%(ext)s')

        if audio_only:
            opts['postprocessors'] = [{
                'key': 'FFmpegExtractAudio',
                'preferredcodec': 'mp3',
                'preferredquality': '192',
            }]

        with yt_dlp.YoutubeDL(opts) as ydl:
            info = ydl.extract_info(url, download=True)
            
            # Record to history
            history.add({
                "VideoId": info.get('id'),
                "Title": info.get('title'),
                "Channel": info.get('uploader'),
                "Platform": "YouTube",
                "Path": ydl.prepare_filename(info),
                "Quality": quality
            })
            
            return info.get('title')

youtube_engine = YouTubeEngine()
