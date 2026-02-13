import sys
import argparse
import asyncio
import logging
from core.engines.youtube import youtube_engine
from core.engines.instagram import instagram_engine
from core.engines.tiktok import tiktok_engine


def main():
    parser = argparse.ArgumentParser(description="EmptyX Downloader Core")
    subparsers = parser.add_subparsers(dest="platform", help="Platform to download from")

    # --- YouTube ---
    yt_parser = subparsers.add_parser("youtube", help="Download from YouTube")
    yt_parser.add_argument("url", nargs="?", help="URL to download")
    yt_parser.add_argument("--quality", default="best", help="Download quality")
    yt_parser.add_argument("--audio-only", action="store_true", help="Download audio only")
    yt_parser.add_argument("--audio-format", default="mp3", help="Audio format (mp3, flac, m4a)")
    yt_parser.add_argument("--output", help="Output directory")

    # 2.0 Features
    yt_parser.add_argument("--batch-file", help="Path to text file with URLs (one per line)")
    yt_parser.add_argument("--resume", action="store_true", help="Resume incomplete downloads")
    yt_parser.add_argument("--archive", help="Path to archive file (skip already downloaded)")
    yt_parser.add_argument("--break-on-existing", action="store_true", help="Stop at already-downloaded video")

    # Filters
    yt_parser.add_argument("--date-after", help="Only videos uploaded after YYYYMMDD")
    yt_parser.add_argument("--date-before", help="Only videos uploaded before YYYYMMDD")
    yt_parser.add_argument("--min-duration", type=int, help="Minimum duration in seconds")
    yt_parser.add_argument("--max-duration", type=int, help="Maximum duration in seconds")
    yt_parser.add_argument("--match-title", help="Regex: only titles matching this pattern")
    yt_parser.add_argument("--reject-title", help="Regex: skip titles matching this pattern")

    # Subtitles
    yt_parser.add_argument("--subs", action="store_true", help="Download subtitles")
    yt_parser.add_argument("--sub-langs", default="en,id", help="Subtitle languages (comma-separated)")

    # SponsorBlock
    yt_parser.add_argument("--sponsorblock", action="store_true", help="Remove sponsor segments")

    # Playlist
    yt_parser.add_argument("--playlist-items", help="Playlist item range (e.g. 1-10, 1,3,5)")
    yt_parser.add_argument("--playlist-reverse", action="store_true", help="Download playlist in reverse")

    # Network
    yt_parser.add_argument("--cookies", help="Path to cookies file (Netscape format)")
    yt_parser.add_argument("--browser-cookies", help="Browser to extract cookies from (chrome, firefox)")
    yt_parser.add_argument("--proxy", help="Proxy URL")
    yt_parser.add_argument("--rate-limit", help="Rate limit (e.g. 5M for 5MB/s)")
    yt_parser.add_argument("--aria2c", action="store_true", help="Use aria2c as external downloader")

    # Concurrent fragments
    yt_parser.add_argument("--concurrent-fragments", type=int, default=4, help="Concurrent fragment downloads")

    # Verbose
    yt_parser.add_argument("--verbose", action="store_true", help="Enable debug logging")

    # --- Instagram (unchanged) ---
    ig_parser = subparsers.add_parser("instagram", help="Download from Instagram")
    ig_parser.add_argument("url", help="URL to download")
    ig_parser.add_argument("--output", help="Output directory")
    ig_parser.add_argument("--stories", action="store_true", help="Download Instagram Stories")
    ig_parser.add_argument("--highlights", action="store_true", help="Download Instagram Highlights")
    ig_parser.add_argument("--tagged", action="store_true", help="Download Instagram Tagged Posts")
    ig_parser.add_argument("--reels", action="store_true", help="Download Instagram Reels")
    ig_parser.add_argument("--smart-update", action="store_true", help="Limit download range for updates")
    ig_parser.add_argument("--fast-mode", action="store_true", help="Disable anti-ban safety pacing (RISKY)")
    ig_parser.add_argument("--no-sleep", action="store_true", help="Disable deep sleep mode")
    ig_parser.add_argument("--no-breaks", action="store_true", help="Disable coffee break pauses")

    # --- TikTok (unchanged) ---
    tt_parser = subparsers.add_parser("tiktok", help="Download from TikTok")
    tt_parser.add_argument("url", help="URL to download")
    tt_parser.add_argument("--output", help="Output directory")
    tt_parser.add_argument("--max-videos", type=int, default=50, help="Max videos from profile")
    tt_parser.add_argument("--no-headless", action="store_true", help="Show browser window")
    tt_parser.add_argument("--safe-mode", action="store_true", help="Stricter safety delays")

    args = parser.parse_args()

    if not args.platform:
        parser.print_help()
        sys.exit(1)

    if args.platform == "youtube":
        _handle_youtube(args)
    elif args.platform == "instagram":
        _handle_instagram(args)
    elif args.platform == "tiktok":
        _handle_tiktok(args)
    else:
        print(f"Platform {args.platform} not supported.")
        sys.exit(1)


def _handle_youtube(args):
    """Route YouTube commands through the 2.0 Download Manager."""
    from core.download_config import DownloadConfig, FilterCriteria, SubtitleConfig, SponsorBlockConfig
    from core.download_manager import DownloadManager, setup_logging
    from core.persistence import PersistenceManager
    from core.config import config as legacy_config

    setup_logging(verbose=getattr(args, "verbose", False))

    # Build filter criteria
    filters = FilterCriteria(
        date_after=args.date_after,
        date_before=args.date_before,
        min_duration=args.min_duration,
        max_duration=args.max_duration,
        match_title=args.match_title,
        reject_title=args.reject_title,
    )

    # Subtitle config
    subtitles = SubtitleConfig(
        enabled=args.subs,
        languages=args.sub_langs.split(",") if args.subs else ["en"],
        embed=True,
    )

    # SponsorBlock config
    sponsorblock = SponsorBlockConfig(
        enabled=args.sponsorblock,
    )

    # Resolve output directory
    output_dir = args.output or legacy_config.get(
        "YouTubePath", legacy_config.get("DefaultPath", ".")
    )

    # Resolve cookies
    cookies_file = args.cookies or legacy_config.get("YouTubeCookiePath")

    # Build playlist-aware output template
    output_template = "%(playlist_title&{}/|)s%(title)s.%(ext)s"

    # Build download config
    dl_config = DownloadConfig(
        output_dir=output_dir,
        output_template=output_template,
        quality=args.quality,
        audio_only=args.audio_only,
        audio_format=getattr(args, "audio_format", "mp3"),
        archive_file=args.archive,
        break_on_existing=args.break_on_existing,
        cookies_file=cookies_file,
        browser_cookies=args.browser_cookies,
        proxy=args.proxy,
        rate_limit=args.rate_limit,
        external_downloader="aria2c" if args.aria2c else None,
        concurrent_fragments=args.concurrent_fragments,
        filters=filters,
        subtitles=subtitles,
        sponsorblock=sponsorblock,
        playlist_items=args.playlist_items,
        playlist_reverse=args.playlist_reverse,
    )

    # Initialize persistence and manager
    db = PersistenceManager()
    manager = DownloadManager(config=dl_config, persistence=db)

    # Handle resume mode
    if args.resume:
        stats = manager.resume()
        _print_stats(stats)
        return

    # Collect URLs
    urls = []
    if args.url:
        urls.append(args.url)
    if args.batch_file:
        try:
            with open(args.batch_file, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line and not line.startswith("#"):
                        urls.append(line)
        except FileNotFoundError:
            print(f"Error: Batch file not found: {args.batch_file}")
            sys.exit(1)

    if not urls:
        print("Error: No URL provided. Use a URL argument or --batch-file.")
        sys.exit(1)

    # Execute
    stats = manager.download(urls)
    _print_stats(stats)


def _print_stats(stats: dict):
    """Print download statistics."""
    print("\n" + "=" * 40)
    print(f"  Downloaded : {stats.get('downloaded', 0)}")
    print(f"  Skipped    : {stats.get('skipped', 0)}")
    print(f"  Failed     : {stats.get('failed', 0)}")
    print(f"  Total      : {stats.get('total', 0)}")
    if stats.get("archived_total"):
        print(f"  Archive    : {stats['archived_total']} videos in library")
    print("=" * 40)


def _handle_instagram(args):
    """Handle Instagram downloads (unchanged from 1.0)."""
    ctype = "posts"
    if args.stories: ctype = "stories"
    elif args.highlights: ctype = "highlights"
    elif args.tagged: ctype = "tagged"
    elif args.reels: ctype = "reels"

    safe_mode = not getattr(args, 'fast_mode', False)
    enable_sleep = not getattr(args, 'no_sleep', False)
    enable_breaks = not getattr(args, 'no_breaks', False)

    print(f"Downloading from Instagram ({ctype}): {args.url}")
    success = instagram_engine.download(
        url=args.url,
        output_dir=args.output,
        smart_update=getattr(args, 'smart_update', False),
        content_type=ctype,
        safe_mode=safe_mode,
        iron_dome=safe_mode,
        enable_sleep=enable_sleep,
        enable_breaks=enable_breaks,
    )
    if success:
        print(f"Success: Downloaded {args.url}")


def _handle_tiktok(args):
    """Handle TikTok downloads (unchanged from 1.0)."""
    url = args.url
    headless = not args.no_headless
    max_videos = args.max_videos

    is_profile = '/@' in url and '/video/' not in url and '/photo/' not in url

    if is_profile:
        username = url.split('/@')[1].split('/')[0].split('?')[0]
        print(f"[TikTok-TitaniumCore] Scouting profile: @{username}")
        result = tiktok_engine.download_profile(
            username=username,
            output_dir=args.output,
            max_videos=max_videos,
            headless=headless,
        )
        if result.get('success'):
            print(f"Success: Downloaded {result.get('downloaded')} videos from @{username}")
            stats = result.get('stats', {})
            print(f"Stats: {stats.get('total_harvests', 0)} harvested, "
                  f"Health: {stats.get('health_status', 'UNKNOWN')}")
        else:
            print(f"Failed: {result.get('error', 'Unknown error')}")
    else:
        print(f"Downloading single TikTok video: {url}")
        title = tiktok_engine.download(url, args.output)
        if title:
            print(f"Success: {title}")


if __name__ == "__main__":
    main()
