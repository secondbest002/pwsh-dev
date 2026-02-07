import yt_dlp
import os
from typing import Dict, Any, Optional
from ..config import config
from ..history import history

class TikTokEngine:
    def __init__(self):
        pass

    def download(self, url: str, output_dir: Optional[str] = None):
        opts: Dict[str, Any] = {
            'quiet': True,
            'no_warnings': True,
            'noprogress': True,
        }

        # Cookies
        cookie_path = config.get('TikTokCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            opts['cookiefile'] = cookie_path

        # Output
        if not output_dir:
            output_dir = config.get('TikTokPath', config.get('DefaultPath', '.'))
        
        opts['outtmpl'] = os.path.join(output_dir, '%(title)s.%(ext)s')

        try:
            with yt_dlp.YoutubeDL(opts) as ydl:
                info = ydl.extract_info(url, download=True)
                
                # Record to history
                history.add({
                    "VideoId": info.get('id'),
                    "Title": info.get('title'),
                    "Channel": info.get('uploader'),
                    "Platform": "TikTok",
                    "Path": ydl.prepare_filename(info)
                })
                
                return info.get('title')
        except Exception as e:
            print(f"[Python-TikTok] Error: {e}")
            return None

tiktok_engine = TikTokEngine()
