"""
Instagram Specialist Engine - EmptyX.Downloader
Single-process gallery-dl engine with strict target parsing, 5-tier auth precedence,
8-tier error classification, UTF-8 streaming, and scrubbed failure logs.
"""
from dataclasses import dataclass
from datetime import date, datetime, timedelta
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from typing import Any, Dict, List, Literal, Optional, Tuple
import urllib.parse

from ..accounts import AccountStore
from ..config import config
from ..history import history
from ..schemas import AccountResult, RunSummary
from ..ui import InstagramUI, scrub_secrets


USERNAME_RE = re.compile(r"^[A-Za-z0-9._]{1,30}$")
IG_DOMAINS = {
    "instagram.com",
    "www.instagram.com",
    "m.instagram.com",
    "instagr.am",
    "www.instagr.am",
}
RESERVED_ROOTS = {
    "p",
    "reel",
    "reels",
    "tv",
    "stories",
    "explore",
    "accounts",
    "direct",
    "share",
    "about",
    "developer",
    "legal",
    "privacy",
    "terms",
    "api",
    "static",
}
MEDIA_EXTS = (".jpg", ".jpeg", ".png", ".webp", ".gif", ".heic", ".mp4", ".mov", ".webm")
_ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
_META_LINE_RE = re.compile(r"^\[EMPTYX_META\]\s+user_id=([0-9]*)\s+username=([A-Za-z0-9._]*)$")
_VALID_TABS = ("posts", "reels", "stories", "highlights", "tagged")

_MEDIA_ROUTE_RE = re.compile(
    r"^/(?:([A-Za-z0-9._]{1,30})/)?(p|reel|reels|tv)/([A-Za-z0-9_-]+)/?$"
)
_SHARE_ROUTE_RE = re.compile(r"^/share/(?:(?:p|tv|reel|reels)/)?([A-Za-z0-9_-]+)/?$")
_HIGHLIGHT_ROUTE_RE = re.compile(r"^/stories/highlights/([0-9]+)/?$")
_STORY_ITEM_ROUTE_RE = re.compile(r"^/stories/([A-Za-z0-9._]{1,30})/([0-9]+)/?$")
_STORY_USER_ROUTE_RE = re.compile(r"^/stories/([A-Za-z0-9._]{1,30})/?$")
_PROFILE_ROUTE_RE = re.compile(
    r"^/([A-Za-z0-9._]{1,30})(?:/(?:posts|reels|highlights|tagged))?/?$"
)

_COOKIE_ERROR_MARKERS = (
    "could not be decrypted",
    "database is locked",
    "cookies: failed to load",
    "invalid netscape",
    "dpapi",
    "app-bound",
)
_RATE_LIMIT_RE = re.compile(
    r"\b429\b|please wait a few minutes|checkpoint_required|challenge_required|challengeerror|redirect to challenge"
)
_AUTH_ERROR_MARKERS = (
    "login required",
    "redirect to login",
    "authenticated cookies",
    "authrequired",
    "authenticationerror",
)


@dataclass
class ParsedTarget:
    kind: Literal["profile", "media"]
    target_url: str
    history_id: str
    username: Optional[str] = None


_DAILY_LOG_RE = re.compile(r"^ig-(\d{8})\.log$")
_LOG_RETENTION_DAYS = 14


def _get_logs_dir() -> Path:
    appdata = os.environ.get("APPDATA", "")
    base = Path(appdata) if appdata else Path.home()
    return base / "EmptyX" / "Downloader" / "logs"


def _prune_old_logs(logs_dir: Path, keep_days: int = _LOG_RETENTION_DAYS) -> None:
    """Remove daily Instagram failure logs older than keep_days."""
    cutoff = date.today() - timedelta(days=keep_days)
    for entry in logs_dir.glob("ig-*.log"):
        match = _DAILY_LOG_RE.match(entry.name)
        if not match:
            continue
        try:
            file_day = datetime.strptime(match.group(1), "%Y%m%d").date()
        except ValueError:
            continue
        if file_day < cutoff:
            try:
                entry.unlink()
            except OSError:
                pass


def write_failure_log(title: str, output_text: str) -> Optional[Path]:
    """Append scrubbed failure diagnostics to daily rotating %APPDATA%\\EmptyX\\Downloader\\logs\\ig-YYYYMMDD.log."""
    try:
        logs_dir = _get_logs_dir()
        logs_dir.mkdir(parents=True, exist_ok=True)
        _prune_old_logs(logs_dir)
        log_path = logs_dir / f"ig-{date.today().strftime('%Y%m%d')}.log"
        stamp = time.strftime("%Y-%m-%d %H:%M:%S")
        safe_title = scrub_secrets(title or "")
        body = scrub_secrets(output_text or "(no output)")
        content = f"[{stamp}] {safe_title}\n{body}\n\n"
        with open(log_path, "a", encoding="utf-8", errors="replace") as f:
            f.write(content)
        return log_path
    except Exception:
        return None


def _early_failure(
    ui: InstagramUI,
    target: str,
    kind: str,
    history_id: str,
    error_category: str,
    exit_code: int,
    log_title: str,
    hint: str,
    started: float,
) -> AccountResult:
    """Log failure, render diagnostic panel with log hint, and return structured AccountResult."""
    log_path = write_failure_log(log_title, hint)
    res = AccountResult(
        target=target,
        kind=kind,
        history_id=history_id,
        success=False,
        error_category=error_category,
        exit_code=exit_code,
        duration_seconds=round(time.monotonic() - started, 3),
        hint=hint,
    )
    ui.render_failure_panel(res, log_path=log_path)
    return res


def parse_target(raw_input: str) -> ParsedTarget:
    """Parse and validate an Instagram handle or URL, stripping query/fragment noise."""
    raw = (raw_input or "").strip()
    if not raw:
        raise ValueError("Empty Instagram target.")

    lower_raw = raw.lower()
    is_url = (
        "://" in raw
        or lower_raw.startswith(
            (
                "instagram.com/",
                "www.instagram.com/",
                "m.instagram.com/",
                "instagr.am/",
                "www.instagr.am/",
            )
        )
        or "/" in raw
    )

    if is_url:
        candidate = raw if "://" in raw else f"https://{raw}"
        parsed = urllib.parse.urlparse(candidate)
        host = (parsed.hostname or "").lower()
        if host not in IG_DOMAINS:
            raise ValueError(f"Unsupported URL or domain: {raw_input}")

        stripped_path = parsed.path.strip("/")
        clean_path = f"/{stripped_path}" if stripped_path else "/"

        m = _SHARE_ROUTE_RE.match(clean_path)
        if m:
            share_id = m.group(1)
            return ParsedTarget(
                kind="media",
                target_url=f"https://www.instagram.com{clean_path}/",
                history_id=f"share:{share_id}",
                username=None,
            )

        m = _MEDIA_ROUTE_RE.match(clean_path)
        if m:
            opt_user, route_kind, shortcode = m.groups()
            if opt_user and (opt_user in (".", "..") or opt_user.lower() in RESERVED_ROOTS):
                raise ValueError(f"Invalid Instagram user in media URL: {raw_input}")
            prefix_map = {"p": "post", "reel": "reel", "reels": "reel", "tv": "tv"}
            prefix = prefix_map[route_kind]
            return ParsedTarget(
                kind="media",
                target_url=f"https://www.instagram.com{clean_path}/",
                history_id=f"{prefix}:{shortcode}",
                username=opt_user,
            )

        m = _HIGHLIGHT_ROUTE_RE.match(clean_path)
        if m:
            hid = m.group(1)
            return ParsedTarget(
                kind="media",
                target_url=f"https://www.instagram.com/stories/highlights/{hid}/",
                history_id=f"highlight:{hid}",
                username=None,
            )

        m = _STORY_ITEM_ROUTE_RE.match(clean_path)
        if m:
            user, sid = m.groups()
            if user in (".", "..") or user.lower() in ("highlights", "me"):
                raise ValueError(f"Invalid Instagram story user: {raw_input}")
            return ParsedTarget(
                kind="media",
                target_url=f"https://www.instagram.com/stories/{user}/{sid}/",
                history_id=f"story:{user}:{sid}",
                username=user,
            )

        m = _STORY_USER_ROUTE_RE.match(clean_path)
        if m:
            user = m.group(1)
            if user in (".", "..") or user.lower() in ("highlights", "me"):
                raise ValueError(f"Invalid Instagram story user: {raw_input}")
            return ParsedTarget(
                kind="profile",
                target_url=f"https://www.instagram.com/{user}/",
                history_id=user,
                username=user,
            )

        m = _PROFILE_ROUTE_RE.match(clean_path)
        if m:
            user = m.group(1)
            if user in (".", "..") or user.lower() in RESERVED_ROOTS:
                raise ValueError(f"Reserved or invalid Instagram profile route: {raw_input}")
            return ParsedTarget(
                kind="profile",
                target_url=f"https://www.instagram.com/{user}/",
                history_id=user,
                username=user,
            )

        raise ValueError(f"Unsupported or incomplete Instagram URL: {raw_input}")

    handle = raw[1:] if raw.startswith("@") else raw
    if not USERNAME_RE.match(handle) or handle in (".", ".."):
        raise ValueError(f"Invalid Instagram username: {raw_input}")

    return ParsedTarget(
        kind="profile",
        target_url=f"https://www.instagram.com/{handle}/",
        history_id=handle,
        username=handle,
    )


def classify_error(
    rc: int,
    output_text: str,
    auth_supplied: bool,
    is_authenticated: bool,
    downloaded: int,
) -> Tuple[str, int]:
    """Classify gallery-dl outcome using strict 8-tier precedence."""
    low = (output_text or "").lower()

    if auth_supplied and (rc != 0 or downloaded == 0):
        if any(marker in low for marker in _COOKIE_ERROR_MARKERS):
            return ("COOKIE_ACCESS_ERROR", 2)

    if (
        (rc & 8) != 0
        or _RATE_LIMIT_RE.search(low)
        or (low.count("http redirect to home page") >= 2 and rc != 0)
    ):
        return ("RATE_LIMITED", 3)

    if (
        (rc & 16) != 0
        or any(marker in low for marker in _AUTH_ERROR_MARKERS)
        or (not is_authenticated and "topsearch" in low and "404" in low)
    ):
        return ("AUTH_REQUIRED", 2)

    if "posts are private" in low or "is private" in low:
        return ("PRIVATE_ACCOUNT", 2)

    if (rc & 4) != 0 and ("404" in low or "notfounderror" in low or "not found" in low):
        return ("NOT_FOUND", 1)

    if (rc & 32) != 0:
        return ("INPUT_ERROR", 1)

    if rc != 0:
        return ("EXECUTION_ERROR", 1)

    return ("OK", 0)


class InstagramEngine:
    """
    Specialist Instagram Archival Engine.
    Handles bulk downloads for posts, reels, stories, highlights, and direct media URLs.
    """

    def __init__(self):
        self.bin = self._resolve_binary()
        self.config_path = Path(__file__).parent.parent.parent / "gallery-dl.conf"

    @staticmethod
    def _resolve_binary() -> str:
        """Prefer gallery-dl inside the active Python environment before global PATH."""
        env_bin_dir = str(Path(sys.executable).parent)
        return (
            shutil.which("gallery-dl", path=env_bin_dir)
            or shutil.which("gallery-dl")
            or "gallery-dl"
        )

    def parse_username(self, raw_input: str) -> str:
        """Backward-compatible wrapper returning clean username or history_id."""
        try:
            parsed = parse_target(raw_input)
            return parsed.username or parsed.history_id
        except ValueError:
            return ""

    @staticmethod
    def _resolve_auth(
        cookies_file: Optional[str],
        browser_cookies: Optional[str],
        anonymous: bool,
    ) -> Tuple[Optional[str], Optional[str], bool, bool, Optional[str]]:
        if cookies_file:
            if not os.path.isfile(cookies_file):
                return (None, None, False, True, "COOKIE_ACCESS_ERROR")
            return (cookies_file, None, True, True, None)

        if browser_cookies:
            return (None, browser_cookies, True, True, None)

        if anonymous:
            return (None, None, False, False, None)

        cfg_cookie = config.get("InstagramCookiePath")
        cfg_browser = config.get("InstagramBrowser")

        if cfg_cookie:
            if os.path.isfile(cfg_cookie):
                return (cfg_cookie, None, True, True, None)
            print(f"[Warning] Configured InstagramCookiePath not found: {cfg_cookie}")

        if cfg_browser:
            return (None, cfg_browser, True, True, None)

        return (None, None, False, False, None)

    @staticmethod
    def _resolve_include(
        content_types: Optional[List[str]],
        is_authenticated: bool,
    ) -> Tuple[List[str], Optional[str]]:
        types_lower = [t.lower() for t in (content_types or []) if t]
        is_implicit_all = ("all" in types_lower or len(types_lower) == 0)

        if not is_authenticated and ("stories" in types_lower or "highlights" in types_lower):
            return ([], "AUTH_REQUIRED")

        if is_implicit_all:
            if is_authenticated:
                tabs = ["posts", "reels", "stories", "highlights"]
            else:
                tabs = ["posts", "reels"]
                print("[Warning] Anonymous mode: narrowing --all to posts,reels (skipping stories, highlights).")
            if "tagged" in types_lower:
                tabs.append("tagged")
            return (tabs, None)

        tabs = [tab for tab in _VALID_TABS if tab in types_lower]
        if not tabs:
            tabs = ["posts", "reels", "stories", "highlights"] if is_authenticated else ["posts", "reels"]
        return (tabs, None)

    def _build_command(
        self,
        parsed: ParsedTarget,
        include_tabs: List[str],
        output_dir: Optional[str],
        eff_cookie: Optional[str],
        eff_browser: Optional[str],
        archive_file: Optional[str],
        smart_update: bool,
        abort_after: int,
        max_items: Optional[int],
        dry_run: bool,
        fast_mode: bool,
        emergency_mode: bool,
        verbose: bool,
        metadata: bool,
        rate_limit: Optional[str] = None,
        proxy: Optional[str] = None,
    ) -> List[str]:
        """Compile single-process gallery-dl CLI arguments."""
        args = [self.bin]

        if self.config_path.exists():
            args.extend(["--config", str(self.config_path)])

        dest_dir = output_dir or config.get("InstagramPath", config.get("DefaultPath", "E:\\IDM\\IG"))
        args.extend(["--destination", dest_dir])

        if dry_run:
            args.append("--simulate")
        else:
            effective_archive = archive_file or config.get(
                "InstagramArchivePath",
                os.path.join(dest_dir, ".archive", "gallery_dl_archive.sqlite"),
            )
            if effective_archive:
                archive_dir = os.path.dirname(effective_archive)
                if archive_dir and not os.path.exists(archive_dir):
                    os.makedirs(archive_dir, exist_ok=True)
                args.extend(["--download-archive", effective_archive])

        if eff_cookie:
            args.extend(["--cookies", eff_cookie])
        elif eff_browser:
            args.extend(["--cookies-from-browser", eff_browser])

        if parsed.kind == "profile" and include_tabs:
            args.extend(["-o", f"extractor.instagram.include={','.join(include_tabs)}"])

        if smart_update and abort_after > 0:
            args.extend(["--abort", str(abort_after)])

        if max_items is not None and max_items > 0:
            args.extend(["--range", f"1-{max_items}"])

        if metadata:
            args.append("--write-metadata")

        if not dry_run:
            args.extend([
                "--Print",
                "post:[EMPTYX_META] user_id={owner_id|user[id]|user[pk]:?//} username={username:?//}",
            ])

        if verbose:
            logs_dir = _get_logs_dir()
            logs_dir.mkdir(parents=True, exist_ok=True)
            args.extend(["--write-log", str(logs_dir / "gallery-dl.log")])

        if emergency_mode:
            args.extend(["--sleep-request", "8-15", "--sleep", "10-20"])
        elif fast_mode:
            args.extend(["--sleep-request", "0.5", "--sleep", "0.5"])

        if rate_limit and str(rate_limit).strip():
            args.extend(["--limit-rate", str(rate_limit).strip()])
        if proxy and str(proxy).strip():
            args.extend(["--proxy", str(proxy).strip()])

        args.append(parsed.target_url)
        return args

    def download_account(
        self,
        target: str,
        output_dir: Optional[str] = None,
        content_types: Optional[List[str]] = None,
        cookies_file: Optional[str] = None,
        browser_cookies: Optional[str] = None,
        archive_file: Optional[str] = None,
        smart_update: bool = False,
        abort_after: int = 5,
        max_items: Optional[int] = None,
        dry_run: bool = False,
        fast_mode: bool = False,
        emergency_mode: bool = False,
        anonymous: bool = False,
        verbose: bool = False,
        metadata: bool = False,
        no_color: bool = False,
    ) -> AccountResult:
        """Archive a single Instagram profile or media URL via one gallery-dl process."""
        started = time.monotonic()
        ui = InstagramUI(no_color=no_color)

        try:
            parsed = parse_target(target)
        except ValueError as exc:
            msg = str(exc)
            print(f"[Instagram] Invalid target '{target}': {msg}")
            return _early_failure(
                ui=ui,
                target=target,
                kind="unknown",
                history_id="",
                error_category="INPUT_ERROR",
                exit_code=1,
                log_title=f"Invalid target: {target}",
                hint=msg,
                started=started,
            )

        eff_cookie, eff_browser, is_authenticated, auth_supplied, auth_err = self._resolve_auth(
            cookies_file=cookies_file,
            browser_cookies=browser_cookies,
            anonymous=anonymous,
        )
        if auth_err == "COOKIE_ACCESS_ERROR":
            hint = f"Explicit cookies file not found: {cookies_file}"
            print(f"[Error] {hint}")
            return _early_failure(
                ui=ui,
                target=target,
                kind=parsed.kind,
                history_id=parsed.history_id,
                error_category="COOKIE_ACCESS_ERROR",
                exit_code=2,
                log_title=f"Cookie error for {parsed.history_id}",
                hint=hint,
                started=started,
            )

        if not is_authenticated:
            print("[Warning] Running in Anonymous Mode (no cookies/browser session).")

        include_tabs: List[str] = []
        if parsed.kind == "profile":
            include_tabs, include_err = self._resolve_include(content_types, is_authenticated)
            if include_err == "AUTH_REQUIRED":
                hint = "Stories and Highlights require authenticated cookies or browser session."
                print(f"[Error] {hint}")
                return _early_failure(
                    ui=ui,
                    target=target,
                    kind=parsed.kind,
                    history_id=parsed.history_id,
                    error_category="AUTH_REQUIRED",
                    exit_code=2,
                    log_title=f"Auth required for {parsed.history_id}",
                    hint=hint,
                    started=started,
                )

        cmd = self._build_command(
            parsed=parsed,
            include_tabs=include_tabs,
            output_dir=output_dir,
            eff_cookie=eff_cookie,
            eff_browser=eff_browser,
            archive_file=archive_file,
            smart_update=smart_update,
            abort_after=abort_after,
            max_items=max_items,
            dry_run=dry_run,
            fast_mode=fast_mode,
            emergency_mode=emergency_mode,
            verbose=verbose,
            metadata=metadata,
        )

        label = f"@{parsed.username}" if parsed.username else parsed.history_id
        scope_label = ", ".join(include_tabs) if include_tabs else "direct-media"
        if eff_cookie:
            auth_label = f"Cookie File ({eff_cookie})"
        elif eff_browser:
            auth_label = f"Browser ({eff_browser})"
        else:
            auth_label = "Anonymous"
        try:
            from gallery_dl import version as _gdl_ver
            gdl_version = _gdl_ver.__version__
        except Exception:
            gdl_version = ""

        ui.render_account_header(
            target_label=label,
            target_url=parsed.target_url,
            scope_label=scope_label,
            auth_label=auth_label,
            gdl_version=gdl_version,
            dry_run=dry_run,
        )
        print(f" -> Fetching: {parsed.target_url}")

        env = os.environ.copy()
        env["PYTHONUTF8"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"

        downloaded = 0
        skipped = 0
        simulated = 0
        captured_user_id: Optional[str] = None
        captured_username: Optional[str] = None
        captured_lines: List[str] = []
        rc = 0
        subprocess_exc: Optional[str] = None

        try:
            process = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
                env=env,
            )

            if process.stdout is not None:
                for raw_line in process.stdout:
                    clean_line = _ANSI_RE.sub("", raw_line).strip()
                    if not clean_line:
                        continue

                    meta_match = _META_LINE_RE.match(clean_line)
                    if meta_match:
                        uid_part, uname_part = meta_match.groups()
                        if uid_part:
                            captured_user_id = uid_part
                        if uname_part:
                            captured_username = uname_part
                        continue

                    captured_lines.append(clean_line)

                    if clean_line.startswith("#"):
                        inner = clean_line.lstrip("#").strip().lower()
                        if dry_run:
                            if inner.endswith(MEDIA_EXTS) and not inner.endswith(".json"):
                                simulated += 1
                            ui.render_status(f"    [DryRun] {os.path.basename(clean_line.lstrip('#').strip())}")
                        else:
                            skipped += 1
                            ui.render_status(f"    Skipping existing: {os.path.basename(clean_line.lstrip('#').strip())}")
                    else:
                        media_candidate = clean_line.lstrip("*✔ ").strip().lower()
                        if (
                            not dry_run
                            and media_candidate.endswith(MEDIA_EXTS)
                            and not media_candidate.endswith(".json")
                        ):
                            downloaded += 1
                            ui.render_status(f"    Downloaded: {os.path.basename(clean_line)}")
                        else:
                            ui.render_status(f"    {clean_line}")

            rc = process.wait()
        except Exception as exc:
            subprocess_exc = str(exc)
            captured_lines.append(subprocess_exc)
            print(f"    [Error] Failed running gallery-dl: {exc}")
            rc = 1

        combined_output = "\n".join(captured_lines)
        if subprocess_exc is not None:
            error_category, exit_code = ("EXECUTION_ERROR", 1)
        else:
            error_category, exit_code = classify_error(
                rc=rc,
                output_text=combined_output,
                auth_supplied=auth_supplied,
                is_authenticated=is_authenticated,
                downloaded=downloaded,
            )

        if not dry_run and captured_user_id:
            resolved_name = captured_username or parsed.username
            if resolved_name:
                try:
                    ident, old_handle = AccountStore().record_identity(captured_user_id, resolved_name)
                    if old_handle:
                        ui.render_status(
                            f"[Warning] Account rename detected (user_id={ident.user_id}): "
                            f"@{old_handle} -> @{ident.current_username}"
                        )
                except Exception:
                    pass

        success = exit_code == 0
        hint = "" if success else f"{error_category} (rc={rc})"
        if error_category == "NOT_FOUND" and parsed.username:
            try:
                known = AccountStore().find_by_username(parsed.username)
                if known and known.current_username.lower() != parsed.username.lower():
                    hint = (
                        f"{hint}; @{parsed.username} previously renamed to "
                        f"@{known.current_username} (user_id={known.user_id})"
                    )
            except Exception:
                pass

        log_path: Optional[Path] = None
        if exit_code != 0:
            log_path = write_failure_log(
                f"Target={parsed.history_id} Category={error_category} ExitCode={exit_code} RawRC={rc}",
                combined_output,
            )

        if not dry_run:
            try:
                history.add(
                    {
                        "VideoId": parsed.history_id,
                        "Account": parsed.username or parsed.history_id,
                        "Platform": "Instagram",
                        "ContentTypes": include_tabs if parsed.kind == "profile" else ["media"],
                        "Success": success,
                        "ErrorCategory": None if success else error_category,
                        "Timestamp": time.strftime("%Y-%m-%d %H:%M:%S"),
                    }
                )
            except Exception:
                pass

        res = AccountResult(
            target=target,
            kind=parsed.kind,
            history_id=parsed.history_id,
            success=success,
            error_category=error_category,
            exit_code=exit_code,
            downloaded=downloaded,
            skipped=skipped,
            simulated=simulated,
            duration_seconds=round(time.monotonic() - started, 3),
            hint=hint,
            user_id=captured_user_id,
        )
        if exit_code != 0:
            ui.render_failure_panel(res, log_path=log_path)
        return res

    def download_batch(
        self,
        targets: List[str],
        output_dir: Optional[str] = None,
        content_types: Optional[List[str]] = None,
        cookies_file: Optional[str] = None,
        browser_cookies: Optional[str] = None,
        archive_file: Optional[str] = None,
        smart_update: bool = False,
        abort_after: int = 5,
        max_items: Optional[int] = None,
        dry_run: bool = False,
        fast_mode: bool = False,
        emergency_mode: bool = False,
        anonymous: bool = False,
        verbose: bool = False,
        account_delay: float = 3.0,
        metadata: bool = False,
        no_color: bool = False,
    ) -> RunSummary:
        """Archive multiple accounts sequentially, short-circuiting on exit 2 or 3."""
        ui = InstagramUI(no_color=no_color)
        clean_targets = [
            t.strip() for t in targets if t and t.strip() and not t.strip().startswith("#")
        ]
        total = len(clean_targets)
        results: List[AccountResult] = []
        overall_exit_code = 0
        overall_category = "OK"

        effective_delay = max(account_delay, 15.0) if emergency_mode else account_delay

        print(f"\nStarting batch archive for {total} target(s)...")

        for idx, clean_target in enumerate(clean_targets, 1):
            print(f"\n[{idx}/{total}] Processing target: {clean_target}")

            res = self.download_account(
                target=clean_target,
                output_dir=output_dir,
                content_types=content_types,
                cookies_file=cookies_file,
                browser_cookies=browser_cookies,
                archive_file=archive_file,
                smart_update=smart_update,
                abort_after=abort_after,
                max_items=max_items,
                dry_run=dry_run,
                fast_mode=fast_mode,
                emergency_mode=emergency_mode,
                anonymous=anonymous,
                verbose=verbose,
                metadata=metadata,
                no_color=no_color,
            )
            results.append(res)

            if res.exit_code > overall_exit_code:
                overall_exit_code = res.exit_code
                overall_category = res.error_category

            if res.exit_code in (2, 3):
                print(
                    f"[Batch] Short-circuiting remaining targets due to {res.error_category} (exit {res.exit_code})."
                )
                break

            if idx < total and effective_delay > 0:
                print(f"Waiting {effective_delay:.1f}s before next target...")
                time.sleep(effective_delay)

        succeeded = sum(1 for r in results if r.success)
        failed = sum(1 for r in results if not r.success)
        downloaded = sum(r.downloaded for r in results)
        skipped = sum(r.skipped for r in results)
        simulated = sum(r.simulated for r in results)

        summary = RunSummary(
            exit_code=overall_exit_code,
            error_category=overall_category,
            accounts=results,
            totals={
                "accounts": len(results),
                "succeeded": succeeded,
                "failed": failed,
                "downloaded": downloaded,
                "skipped": skipped,
                "simulated": simulated,
            },
        )
        ui.render_summary_table(summary)
        return summary


# Singleton instance
instagram_engine = InstagramEngine()
