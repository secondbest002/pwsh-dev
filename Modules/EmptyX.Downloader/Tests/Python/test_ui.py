#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/ui.py (IMP-11).
"""

import io
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

from core.schemas import AccountResult, RunSummary  # noqa: E402
from core.ui import InstagramUI  # noqa: E402

_ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


class TestUI(unittest.TestCase):
    def test_non_tty_and_no_color_emit_clean_text_without_ansi_escapes(self):
        buf = io.StringIO()
        ui = InstagramUI(no_color=True)
        with mock.patch("sys.stdout", buf):
            ui.render_account_header(
                target_label="@nasa",
                target_url="https://www.instagram.com/nasa/",
                scope_label="posts, reels",
                auth_label="Anonymous",
                gdl_version="1.32.21",
                dry_run=False,
            )
            acc_ok = AccountResult(
                target="nasa",
                kind="profile",
                history_id="nasa",
                success=True,
                error_category="OK",
                exit_code=0,
                downloaded=5,
                skipped=2,
                duration_seconds=1.5,
            )
            acc_fail = AccountResult(
                target="locked",
                kind="profile",
                history_id="locked",
                success=False,
                error_category="AUTH_REQUIRED",
                exit_code=2,
                duration_seconds=0.4,
                hint="sessionid=supersecret999 login required",
            )
            summary = RunSummary(
                exit_code=2,
                error_category="AUTH_REQUIRED",
                accounts=[acc_ok, acc_fail],
                totals={"accounts": 2, "succeeded": 1, "failed": 1, "downloaded": 5, "skipped": 2, "simulated": 0},
            )
            ui.render_failure_panel(
                acc_fail,
                log_path=Path("C:/Logs/ig-20261127.log"),
            )
            ui.render_summary_table(summary)

        out = buf.getvalue()
        self.assertIsNone(_ANSI_RE.search(out))
        self.assertIn("@nasa", out)
        self.assertIn("posts, reels", out)
        self.assertIn("Account", out)
        self.assertIn("Status", out)
        self.assertIn("Skipped", out)
        self.assertIn("Duration", out)
        self.assertIn("Note", out)
        self.assertIn("AUTH_REQUIRED", out)
        self.assertIn("Set-IGAuth", out)
        self.assertIn("ig-20261127.log", out)
        self.assertNotIn("supersecret999", out)
        self.assertIn("[REDACTED]", out)

    def test_redirected_stdout_auto_degrades_without_tty(self):
        buf = io.StringIO()
        # Even without no_color=True, non-TTY StringIO must auto-degrade cleanly without ANSI codes
        ui = InstagramUI(no_color=False)
        with mock.patch("sys.stdout", buf):
            ui.render_summary_table(
                RunSummary(
                    exit_code=0,
                    error_category="OK",
                    accounts=[
                        AccountResult(
                            target="esa",
                            kind="profile",
                            history_id="esa",
                            success=True,
                            error_category="OK",
                            exit_code=0,
                            downloaded=1,
                            skipped=0,
                            duration_seconds=0.8,
                        )
                    ],
                    totals={"accounts": 1, "succeeded": 1, "failed": 0, "downloaded": 1, "skipped": 0, "simulated": 0},
                )
            )
        out = buf.getvalue()
        self.assertIsNone(_ANSI_RE.search(out))
        self.assertIn("esa", out)


if __name__ == "__main__":
    unittest.main(verbosity=2)
