#!/usr/bin/env python3
"""
ytdlp_wrapper.py :: yt-dlp Python Bridge for EmptyX.Downloader

Provides enhanced yt-dlp functionality with:
- Rich progress bars
- Structured metadata extraction
- Clean error handling
- JSON output for PowerShell consumption
"""

import sys
import json
import argparse
from pathlib import Path
from typing import Optional, Dict, Any

try:
    import yt_dlp
except ImportError:
    print(json.dumps({
        "success": False,
        "error": "yt-dlp not installed. Run: pip install yt-dlp"
    }))
    sys.exit(1)

try:
    from rich.console import Console
    from rich.progress import Progress, SpinnerColumn, BarColumn, TextColumn, TimeRemainingColumn
    RICH_AVAILABLE = True
except ImportError:
    RICH_AVAILABLE = False


class DownloadProgress:
    """Progress hook for yt-dlp with Rich integration."""
    
    def __init__(self, console: Optional['Console'] = None):
        self.console = console
        self.current_file = ""
        
    def __call__(self, d: Dict[str, Any]) -> None:
        if d['status'] == 'downloading':
            if RICH_AVAILABLE and self.console:
                # Rich progress is handled externally
                pass
            else:
                # Fallback: simple progress output
                percent = d.get('_percent_str', 'N/A')
                speed = d.get('_speed_str', 'N/A')
                eta = d.get('_eta_str', 'N/A')
                print(f"\r  󰇚  {percent} | {speed} | ETA: {eta}", end='', flush=True)
                
        elif d['status'] == 'finished':
            filename = d.get('filename', 'Unknown')
            print(f"\n  ✓ Downloaded: {Path(filename).name}")
            
        elif d['status'] == 'error':
            print(f"\n  ✗ Error: {d.get('error', 'Unknown error')}")


def get_metadata(url: str) -> Dict[str, Any]:
    """
    Extract metadata without downloading.
    
    Args:
        url: Video URL
        
    Returns:
        Dictionary containing video metadata
    """
    ydl_opts = {
        'quiet': True,
        'no_warnings': True,
        'extract_flat': False,
    }
    
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=False)
            
            return {
                "success": True,
                "data": {
                    "id": info.get('id'),
                    "title": info.get('title'),
                    "description": info.get('description', '')[:500],
                    "uploader": info.get('uploader'),
                    "uploader_id": info.get('uploader_id'),
                    "channel": info.get('channel'),
                    "duration": info.get('duration'),
                    "duration_string": info.get('duration_string'),
                    "upload_date": info.get('upload_date'),
                    "view_count": info.get('view_count'),
                    "like_count": info.get('like_count'),
                    "thumbnail": info.get('thumbnail'),
                    "categories": info.get('categories', []),
                    "tags": info.get('tags', [])[:10],
                    "formats_available": len(info.get('formats', [])),
                }
            }
    except Exception as e:
        return {
            "success": False,
            "error": str(e)
        }


def download_video(
    url: str,
    output_dir: str,
    format_spec: str = "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
    audio_only: bool = False,
    embed_subs: bool = True,
    quiet: bool = False
) -> Dict[str, Any]:
    """
    Download video with specified options.
    
    Args:
        url: Video URL
        output_dir: Output directory path
        format_spec: yt-dlp format specification
        audio_only: Extract audio only
        embed_subs: Embed subtitles
        quiet: Suppress output
        
    Returns:
        Dictionary with download result
    """
    output_path = Path(output_dir)
    output_path.mkdir(parents=True, exist_ok=True)
    
    output_template = str(output_path / "%(title)s.%(ext)s")
    
    ydl_opts = {
        'format': format_spec,
        'outtmpl': output_template,
        'quiet': quiet,
        'no_warnings': quiet,
        'progress_hooks': [DownloadProgress()],
        'noplaylist': True,
    }
    
    if audio_only:
        ydl_opts['format'] = 'bestaudio/best'
        ydl_opts['postprocessors'] = [{
            'key': 'FFmpegExtractAudio',
            'preferredcodec': 'mp3',
            'preferredquality': '320',
        }]
    
    if embed_subs:
        ydl_opts['writesubtitles'] = True
        ydl_opts['subtitleslangs'] = ['en', 'id']
        ydl_opts['postprocessors'] = ydl_opts.get('postprocessors', []) + [{
            'key': 'FFmpegEmbedSubtitle',
        }]
    
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(url, download=True)
            
            # Find the downloaded file
            if audio_only:
                ext = 'mp3'
            else:
                ext = info.get('ext', 'mp4')
            
            expected_filename = ydl.prepare_filename(info)
            if audio_only:
                expected_filename = str(Path(expected_filename).with_suffix('.mp3'))
            
            return {
                "success": True,
                "data": {
                    "id": info.get('id'),
                    "title": info.get('title'),
                    "filepath": expected_filename,
                    "uploader": info.get('uploader'),
                    "duration": info.get('duration'),
                    "format": info.get('format'),
                }
            }
    except yt_dlp.utils.DownloadError as e:
        return {
            "success": False,
            "error": f"Download error: {str(e)}"
        }
    except Exception as e:
        return {
            "success": False,
            "error": str(e)
        }


def main():
    """CLI entry point."""
    parser = argparse.ArgumentParser(
        description='yt-dlp wrapper for EmptyX.Downloader'
    )
    
    subparsers = parser.add_subparsers(dest='command', help='Commands')
    
    # Metadata command
    meta_parser = subparsers.add_parser('metadata', help='Get video metadata')
    meta_parser.add_argument('url', help='Video URL')
    
    # Download command
    dl_parser = subparsers.add_parser('download', help='Download video')
    dl_parser.add_argument('url', help='Video URL')
    dl_parser.add_argument('-o', '--output', required=True, help='Output directory')
    dl_parser.add_argument('-f', '--format', default='best', help='Quality format')
    dl_parser.add_argument('--audio-only', action='store_true', help='Extract audio only')
    dl_parser.add_argument('--embed-subs', action='store_true', help='Embed subtitles')
    dl_parser.add_argument('-q', '--quiet', action='store_true', help='Quiet mode')
    
    args = parser.parse_args()
    
    if args.command == 'metadata':
        result = get_metadata(args.url)
    elif args.command == 'download':
        result = download_video(
            url=args.url,
            output_dir=args.output,
            format_spec=args.format,
            audio_only=args.audio_only,
            embed_subs=args.embed_subs,
            quiet=args.quiet
        )
    else:
        parser.print_help()
        sys.exit(1)
    
    print(json.dumps(result, indent=2, ensure_ascii=False))


if __name__ == '__main__':
    main()
