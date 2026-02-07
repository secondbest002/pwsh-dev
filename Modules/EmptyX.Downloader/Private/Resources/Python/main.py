import sys
import argparse
import asyncio
from core.engines.youtube import youtube_engine
from core.engines.instagram import instagram_engine
from core.engines.tiktok import tiktok_engine

def main():
    parser = argparse.ArgumentParser(description="EmptyX Downloader Core")
    parser.add_argument("platform", choices=["youtube", "instagram", "tiktok"], help="Platform to download from")
    parser.add_argument("url", help="URL to download")
    parser.add_argument("--quality", default="best", help="Download quality")
    parser.add_argument("--audio-only", action="store_true", help="Download audio only")
    parser.add_argument("--output", help="Output directory")
    parser.add_argument("--smart-update", action="store_true", help="Enable smart update (Instagram)")

    args = parser.parse_args()

    if args.platform == "youtube":
        print(f"Downloading from YouTube: {args.url}")
        title = youtube_engine.download(args.url, args.quality, args.audio_only, args.output)
        if title:
            print(f"Success: {title}")
    elif args.platform == "instagram":
        print(f"Downloading from Instagram: {args.url}")
        success = instagram_engine.download(args.url, args.output, args.smart_update)
        if success:
            print(f"Success: Downloaded {args.url}")
    elif args.platform == "tiktok":
        print(f"Downloading from TikTok: {args.url}")
        title = tiktok_engine.download(args.url, args.output)
        if title:
            print(f"Success: {title}")
    else:
        print(f"Platform {args.platform} not supported.")
        sys.exit(1)

if __name__ == "__main__":
    main()
