import subprocess
import os
import json
from typing import List, Optional
from ..config import config
from ..history import history

class InstagramEngine:
    def __init__(self):
        # We assume gallery-dl is in PATH or managed by the system
        # Future enhancement: use DLToolResolver equivalent in Python
        self.bin = "gallery-dl"

    def download(self, url: str, output_dir: Optional[str] = None, smart_update: bool = False):
        args = [self.bin, url]

        # Output
        if not output_dir:
            output_dir = config.get('InstagramPath', config.get('DefaultPath', '.'))
        
        args.extend(["--directory", output_dir])

        # Cookies
        cookie_path = config.get('InstagramCookiePath')
        if cookie_path and os.path.exists(cookie_path):
            args.extend(["--cookies", cookie_path])

        # Smart Update (Limit range)
        if smart_update:
            args.extend(["--range", "1-20"])

        # Execute
        try:
            # We use text=True to get string output and check for success
            result = subprocess.run(args, capture_output=True, text=True, check=True)
            
            # Simple metadata extraction from URL/Output for history
            # In a real "Deep" implementation, we'd parse the output lines
            history.add({
                "Url": url,
                "Platform": "Instagram",
                "DownloadedAt": subprocess.check_output(["date", "/t"] if os.name == "nt" else ["date"]).decode().strip()
            })
            
            return True
        except subprocess.CalledProcessError as e:
            print(f"[Python-Instagram] Error: {e.stderr}")
            return False

instagram_engine = InstagramEngine()
