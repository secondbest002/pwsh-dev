"""
EmptyX Instagram Specialist Archiver - Main CLI Entry Point
Provides strict CLI parsing, single-process execution, Rich UI summary, and RunSummary JSON IPC.
"""
import argparse
import json
import os
import sys
from typing import List, Optional

from core.engines.instagram import RunSummary, instagram_engine, write_failure_log
from core.schemas import model_to_dict
from core.ui import InstagramUI


def _write_json_summary(json_file: Optional[str], summary: RunSummary) -> None:
    if not json_file:
        return
    try:
        parent = os.path.dirname(os.path.abspath(json_file))
        if parent:
            os.makedirs(parent, exist_ok=True)
        with open(json_file, "w", encoding="utf-8") as f:
            json.dump(model_to_dict(summary), f, indent=2, ensure_ascii=False)
    except Exception as exc:
        print(f"[Error] Failed to write JSON summary to {json_file}: {exc}", file=sys.stderr)


def _error_summary(exit_code: int, error_category: str) -> RunSummary:
    return RunSummary(
        exit_code=exit_code,
        error_category=error_category,
        accounts=[],
        totals={
            "accounts": 0,
            "succeeded": 0,
            "failed": 1,
            "downloaded": 0,
            "skipped": 0,
            "simulated": 0,
        },
    )


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="EmptyX Instagram Archiver Core")

    # Target accounts or URLs
    parser.add_argument("targets", nargs="*", help="Account username(s) or URL(s)")
    parser.add_argument("--batch-file", help="Path to text file containing accounts/URLs (one per line)")

    # Content options
    parser.add_argument("--posts", action="store_true", help="Download regular posts & photos/videos")
    parser.add_argument("--reels", action="store_true", help="Download reels")
    parser.add_argument("--stories", action="store_true", help="Download active stories")
    parser.add_argument("--highlights", action="store_true", help="Download story highlights")
    parser.add_argument("--tagged", action="store_true", help="Download tagged posts")
    parser.add_argument("--all", action="store_true", help="Download everything (posts, reels, stories, highlights)")

    # Output & Persistence
    parser.add_argument("--output", help="Root output directory")
    parser.add_argument("--archive", help="Path to archive database/file")

    # Authentication
    parser.add_argument("--cookies", help="Path to Netscape cookies.txt file")
    parser.add_argument("--browser-cookies", help="Browser to extract cookies from (chrome, firefox, edge, brave, opera)")
    parser.add_argument("--anonymous", action="store_true", help="Force anonymous mode (do not fall back to saved config auth)")

    # Pacing & Options
    parser.add_argument("--smart-update", action="store_true", help="Enable incremental abort-after mode")
    parser.add_argument("--abort-after", type=int, default=5, help="Stop after N consecutive previously archived items (default: 5)")
    parser.add_argument("--max-items", type=int, default=None, help="Maximum items to fetch (--range 1-N)")
    parser.add_argument("--dry-run", action="store_true", help="Simulate downloads without writing media, archive, or history")
    parser.add_argument("--fast-mode", action="store_true", help="Use shorter anti-ban sleep delays")
    parser.add_argument("--emergency-mode", action="store_true", help="Use conservative anti-ban delays (overrides --fast-mode)")
    parser.add_argument("--delay", type=float, default=3.0, help="Seconds to wait between accounts in batch")
    parser.add_argument("--verbose", action="store_true", help="Write gallery-dl verbose log")
    parser.add_argument("--metadata", action="store_true", help="Write JSON metadata")
    parser.add_argument("--no-color", action="store_true", help="Disable ANSI color output in terminal UI")
    parser.add_argument("--json-file", default=None, help="Path to write RunSummary JSON IPC output")
    return parser


def main(argv: Optional[List[str]] = None) -> None:
    raw_argv = sys.argv[1:] if argv is None else list(argv)

    # Pre-parse --json-file so early argparse errors still emit JSON IPC
    pre_parser = argparse.ArgumentParser(add_help=False)
    pre_parser.add_argument("--json-file", default=None)
    pre_args, _ = pre_parser.parse_known_args(raw_argv)
    json_file = pre_args.json_file

    parser = _build_parser()
    try:
        args = parser.parse_args(raw_argv)
    except SystemExit as exc:
        if exc.code == 0:
            raise
        _write_json_summary(json_file, _error_summary(1, "INPUT_ERROR"))
        write_failure_log("CLI argument parse failure", " ".join(raw_argv))
        sys.exit(1)

    json_file = args.json_file or json_file

    if args.abort_after < 0:
        msg = f"Invalid --abort-after value: {args.abort_after} (must be >= 0)"
        print(f"[Error] {msg}")
        _write_json_summary(json_file, _error_summary(1, "INPUT_ERROR"))
        write_failure_log("Invalid CLI option", msg)
        sys.exit(1)

    if args.max_items is not None and args.max_items <= 0:
        msg = f"Invalid --max-items value: {args.max_items} (must be > 0)"
        print(f"[Error] {msg}")
        _write_json_summary(json_file, _error_summary(1, "INPUT_ERROR"))
        write_failure_log("Invalid CLI option", msg)
        sys.exit(1)

    # Filter legacy 'instagram' subcommand token if passed as first positional argument
    targets = list(args.targets)
    if targets and targets[0].lower() == "instagram":
        targets.pop(0)

    # Collect targets from batch file if provided
    if args.batch_file:
        if not os.path.exists(args.batch_file):
            msg = f"Batch file not found: {args.batch_file}"
            print(f"[Error] {msg}")
            _write_json_summary(json_file, _error_summary(1, "INPUT_ERROR"))
            write_failure_log("Batch file missing", msg)
            sys.exit(1)
        with open(args.batch_file, "r", encoding="utf-8") as f:
            for line in f:
                line_str = line.strip()
                if line_str and not line_str.startswith("#"):
                    targets.append(line_str)

    if not targets:
        print("[Error] No target account or URL specified.")
        _write_json_summary(json_file, _error_summary(1, "INPUT_ERROR"))
        write_failure_log("Missing target", "No target account or URL specified.")
        sys.exit(1)

    # Determine content types (preserving --tagged alongside --all)
    content_types: List[str] = []
    if args.posts:
        content_types.append("posts")
    if args.reels:
        content_types.append("reels")
    if args.stories:
        content_types.append("stories")
    if args.highlights:
        content_types.append("highlights")
    if args.tagged:
        content_types.append("tagged")

    if args.all or len(content_types) == 0:
        merged = ["all"]
        for extra in ("stories", "highlights", "tagged"):
            if extra in content_types and extra not in merged:
                merged.append(extra)
        content_types = merged

    try:
        if len(targets) == 1:
            res = instagram_engine.download_account(
                target=targets[0],
                output_dir=args.output,
                content_types=content_types,
                cookies_file=args.cookies,
                browser_cookies=args.browser_cookies,
                archive_file=args.archive,
                smart_update=args.smart_update,
                abort_after=args.abort_after,
                max_items=args.max_items,
                dry_run=args.dry_run,
                fast_mode=args.fast_mode,
                emergency_mode=args.emergency_mode,
                anonymous=args.anonymous,
                verbose=args.verbose,
                metadata=args.metadata,
                no_color=args.no_color,
            )
            summary = RunSummary(
                exit_code=res.exit_code,
                error_category=res.error_category,
                accounts=[res],
                totals={
                    "accounts": 1,
                    "succeeded": 1 if res.success else 0,
                    "failed": 0 if res.success else 1,
                    "downloaded": res.downloaded,
                    "skipped": res.skipped,
                    "simulated": res.simulated,
                },
            )
            InstagramUI(no_color=args.no_color).render_summary_table(summary)
        else:
            summary = instagram_engine.download_batch(
                targets=targets,
                output_dir=args.output,
                content_types=content_types,
                cookies_file=args.cookies,
                browser_cookies=args.browser_cookies,
                archive_file=args.archive,
                smart_update=args.smart_update,
                abort_after=args.abort_after,
                max_items=args.max_items,
                dry_run=args.dry_run,
                fast_mode=args.fast_mode,
                emergency_mode=args.emergency_mode,
                anonymous=args.anonymous,
                verbose=args.verbose,
                account_delay=args.delay,
                metadata=args.metadata,
                no_color=args.no_color,
            )
    except Exception as exc:
        msg = f"Unhandled exception in Instagram engine: {exc}"
        print(f"[Error] {msg}")
        summary = _error_summary(1, "EXECUTION_ERROR")
        write_failure_log("Unhandled execution error", msg)

    _write_json_summary(json_file, summary)
    sys.exit(summary.exit_code)


if __name__ == "__main__":
    main()
