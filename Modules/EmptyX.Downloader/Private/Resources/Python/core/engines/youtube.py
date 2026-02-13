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
            'noprogress': False, # Progress hook enabled
            'writethumbnail': True, # Download thumbnail
            'addmetadata': True,    # Add metadata
            'postprocessors': [],   # Initialized empty
            # Aria2c Integration
            'external_downloader': 'aria2c',
            'external_downloader_args': [
                '--min-split-size=1M', 
                '--max-connection-per-server=16', 
                '--split=16'
            ]
        }

        # Cookies
        cookie_path = config.get('YouTubeCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            opts['cookiefile'] = cookie_path

        # Output: Smart Template for Playlists vs Single Videos
        if not output_dir:
            output_dir = config.get('YouTubePath', config.get('DefaultPath', '.'))
        
        # If playlist_index is present, put in subfolder, otherwise flat
        # Note: We use a general template that works for both. 
        # For playlists, yt-dlp automatically handles folder structure if requested, 
        # but we enforce: Output/PlaylistTitle/Title.ext or Output/Title.ext
        
        # We'll use a dynamic template. 
        # %(playlist_title)s is only set if it is a playlist. 
        # But to be safe, we'll let yt-dlp handle the directory structure if it's a playlist
        # by using %(playlist_title)s in the path if available. 
        # However, simplistic approach: default to organized structure.
        
        opts['outtmpl'] = {
            'default': os.path.join(output_dir, '%(title)s.%(ext)s'),
            'pl_thumbnail': '',
            'chapter': os.path.join(output_dir, '%(playlist_title)s', '%(playlist_index)s - %(title)s.%(ext)s') # Fallback attempt
        }
        
        # Better approach for mixed use:
        # Use a flexible template that adapts. 
        # If playlist, use subfolder. If not, don't.
        # simple: Output/%(playlist_title&{} |)s%(title)s.%(ext)s
        # Detailed:
        opts['outtmpl'] = os.path.join(output_dir, '%(playlist_title&{}/|)s%(title)s.%(ext)s')

        # Post-Processors
        if audio_only:
            opts['postprocessors'].append({
                'key': 'FFmpegExtractAudio',
                'preferredcodec': 'mp3',
                'preferredquality': '192',
            })
        
        # Always embed metadata and thumbnail
        opts['postprocessors'].append({'key': 'FFmpegMetadata'})
        opts['postprocessors'].append({'key': 'EmbedThumbnail'})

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
