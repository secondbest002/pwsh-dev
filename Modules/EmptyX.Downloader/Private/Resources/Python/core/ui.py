"""
Rich Console UI (IMP-11) for EmptyX.Downloader Instagram engine.
Auto-degrades cleanly on non-TTY / redirected stdout / --no-color without emitting ANSI codes.
"""
import os
from pathlib import Path
import re
import sys
from typing import Dict, Optional

from .schemas import AccountResult, RunSummary

try:
    from rich.console import Console
    from rich.panel import Panel
    from rich.table import Table

    RICH_AVAILABLE = True
except ImportError:
    RICH_AVAILABLE = False

_COOKIE_KV_RE = re.compile(
    r"(?i)\b(sessionid|csrftoken|ds_user_id|rur|mid|ig_did|shbid|shbts)=([^;\s\"']+)"
)
_HEADER_SECRET_RE = re.compile(
    r"(?im)^(Cookie|Set-Cookie|Authorization|X-CSRFToken)\s*:\s*.*$"
)
_BEARER_RE = re.compile(r"(?i)Bearer\s+[A-Za-z0-9._\-+/=]+")
_NETSCAPE_SECRET_RE = re.compile(
    r"(?im)(\t(?:sessionid|csrftoken|ds_user_id|rur|mid|ig_did|shbid|shbts)\t)[^\r\n]+"
)

REMEDIATION_HINTS: Dict[str, str] = {
    "AUTH_REQUIRED": "Run Set-IGAuth -Browser firefox (or Set-IGAuth -CookiePath <cookies.txt>), then verify with Test-IGAuth.",
    "COOKIE_ACCESS_ERROR": "Verify cookie file path or close Chromium browsers (or switch to Firefox / exported cookies.txt via Set-IGAuth).",
    "RATE_LIMITED": "Instagram rate limit hit. Wait cooldown before retrying or run Get-Instagram -EmergencyMode.",
    "PRIVATE_ACCOUNT": "Target profile is private; authenticate with an account that follows it.",
    "NOT_FOUND": "Profile/media returned 404; verify target username or check accounts.json for handle renames.",
    "INPUT_ERROR": "Check target username/URL format and CLI flags.",
    "EXECUTION_ERROR": "Inspect the diagnostic log file and run Update-DLTools if gallery-dl needs updating.",
}


def scrub_secrets(text: str) -> str:
    """Redact Instagram cookies, auth headers, and tokens before writing logs or UI output."""
    if not text:
        return ""
    scrubbed = _HEADER_SECRET_RE.sub(r"\1: [REDACTED]", text)
    scrubbed = _BEARER_RE.sub("Bearer [REDACTED]", scrubbed)
    scrubbed = _COOKIE_KV_RE.sub(r"\1=[REDACTED]", scrubbed)
    scrubbed = _NETSCAPE_SECRET_RE.sub(r"\1[REDACTED]", scrubbed)
    return scrubbed


class InstagramUI:
    """Rich-powered console renderer with clean non-TTY / --no-color degradation."""

    def __init__(self, no_color: bool = False):
        self.no_color = bool(no_color)

    @staticmethod
    def _is_tty() -> bool:
        return bool(getattr(sys.stdout, "isatty", lambda: False)())

    def _color_enabled(self) -> bool:
        if self.no_color or os.environ.get("NO_COLOR"):
            return False
        return self._is_tty()

    def _console(self) -> Optional["Console"]:
        if not RICH_AVAILABLE:
            return None
        use_color = self._color_enabled()
        return Console(
            file=sys.stdout,
            no_color=not use_color,
            force_terminal=use_color,
            highlight=False,
            soft_wrap=True,
            width=None if use_color else 160,
        )

    def render_account_header(
        self,
        target_label: str,
        target_url: str,
        scope_label: str,
        auth_label: str,
        gdl_version: str = "",
        dry_run: bool = False,
    ) -> None:
        title = f"Archiving {target_label}{' [DRY RUN]' if dry_run else ''}"
        lines = [
            f"Target : {target_url}",
            f"Scope  : {scope_label}",
            f"Auth   : {auth_label}",
        ]
        if gdl_version:
            lines.append(f"Engine : gallery-dl {gdl_version}")
        body = "\n".join(lines)

        console = self._console()
        if console is not None:
            console.print(Panel(body, title=title, expand=False, border_style="cyan"))
        else:
            print(f"\n=== {title} ===")
            print(body)

    def render_status(self, message: str, style: str = "") -> None:
        console = self._console()
        if console is not None and self._color_enabled() and style:
            console.print(message, style=style)
        else:
            print(message)

    def render_summary_table(self, summary: RunSummary) -> None:
        console = self._console()
        if console is not None:
            table = Table(title="Instagram Archive Summary", show_lines=False)
            table.add_column("Account")
            table.add_column("Status")
            table.add_column("New", justify="right")
            table.add_column("Skipped", justify="right")
            table.add_column("Duration", justify="right")
            table.add_column("Note")

            for acc in summary.accounts:
                status = acc.error_category if acc.error_category else ("OK" if acc.success else "FAILED")
                note_parts = []
                if acc.simulated > 0:
                    note_parts.append(f"simulated={acc.simulated}")
                if not acc.success and acc.hint:
                    note_parts.append(scrub_secrets(acc.hint))
                note = "; ".join(note_parts) if note_parts else "-"
                table.add_row(
                    acc.history_id or acc.target,
                    status,
                    str(acc.downloaded),
                    str(acc.skipped),
                    f"{acc.duration_seconds:.2f}s",
                    note,
                )
            console.print(table)
            return

        print("Account | Status | New | Skipped | Duration | Note")
        for acc in summary.accounts:
            note = scrub_secrets(acc.hint) if (not acc.success and acc.hint) else "-"
            print(
                f"{acc.history_id or acc.target} | {acc.error_category} | "
                f"{acc.downloaded} | {acc.skipped} | {acc.duration_seconds:.2f}s | {note}"
            )

    def render_failure_panel(
        self,
        result: AccountResult,
        log_path: Optional[Path] = None,
    ) -> None:
        remediation = REMEDIATION_HINTS.get(result.error_category, REMEDIATION_HINTS["EXECUTION_ERROR"])
        safe_hint = scrub_secrets(result.hint)
        lines = [
            f"Target   : {result.history_id or result.target}",
            f"Category : {result.error_category} (exit {result.exit_code})",
        ]
        if safe_hint:
            lines.append(f"Detail   : {safe_hint}")
        lines.append(f"Action   : {remediation}")
        body = "\n".join(lines)

        console = self._console()
        if console is not None:
            console.print(Panel(body, title="Diagnostic Summary", expand=False, border_style="red"))
        else:
            print("[Failure Diagnostics]")
            print(body)

        if log_path is not None:
            # Keep full path on one unbroken line regardless of terminal width
            print(f"    [Log] Details saved to: {log_path}")
