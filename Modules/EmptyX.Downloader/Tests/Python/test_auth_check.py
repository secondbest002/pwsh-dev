#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/auth_check.py (Blueprint 01: ds_user_id extraction,
masking, session_key resolution, and --min-cookie-hours freshness threshold).
"""

import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

from core.auth_check import check_auth, main, validate_netscape_cookies  # noqa: E402


def _write_netscape_cookies(
    directory: str,
    *,
    session_exp: int,
    ds_user_id: str | None = "123456789",
    filename: str = "cookies.txt",
) -> str:
    path = os.path.join(directory, filename)
    lines = [
        "# Netscape HTTP Cookie File",
        f".instagram.com\tTRUE\t/\tTRUE\t{session_exp}\tsessionid\tsecret_session_token_value",
        f".instagram.com\tTRUE\t/\tTRUE\t{session_exp}\tcsrftoken\tcsrf_token_value",
    ]
    if ds_user_id is not None:
        lines.append(f".instagram.com\tTRUE\t/\tTRUE\t{session_exp}\tds_user_id\t{ds_user_id}")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")
    return path


class TestAuthCheckBlueprint01(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.fixed_now = 1_750_000_000.0

    def test_extracts_ds_user_id_masked_and_expiry_hours(self):
        exp_ts = int(self.fixed_now + 72.0 * 3600)
        cookie_path = _write_netscape_cookies(self.tmp.name, session_exp=exp_ts, ds_user_id="123456789")

        res = validate_netscape_cookies(cookie_path, now_ts=self.fixed_now)
        self.assertTrue(res["is_valid"])
        self.assertEqual(res["ds_user_id"], "123456789")
        self.assertEqual(res["ds_user_id_masked"], "1234****89")
        self.assertEqual(res["cookie_expires_in_hours"], 72.0)

        report = check_auth(cookies_file=cookie_path, skip_binary_check=True, now_ts=self.fixed_now)
        self.assertTrue(report["is_valid"])
        self.assertEqual(report["session_key"], "uid:123456789")
        self.assertEqual(report["ds_user_id"], "123456789")
        self.assertEqual(report["ds_user_id_masked"], "1234****89")
        self.assertEqual(report["cookie_expires_in_hours"], 72.0)

    def test_ignores_non_numeric_ds_user_id_and_falls_back_session_key(self):
        exp_ts = int(self.fixed_now + 96.0 * 3600)
        cookie_path = _write_netscape_cookies(
            self.tmp.name,
            session_exp=exp_ts,
            ds_user_id="invalid_non_numeric",
            filename="alt_cookies.txt",
        )

        res = validate_netscape_cookies(cookie_path, now_ts=self.fixed_now)
        self.assertTrue(res["is_valid"])
        self.assertIsNone(res["ds_user_id"])
        self.assertIsNone(res["ds_user_id_masked"])

        report = check_auth(cookies_file=cookie_path, skip_binary_check=True, now_ts=self.fixed_now)
        self.assertEqual(report["session_key"], "cookies:alt_cookies.txt")

    def test_session_key_resolution_for_browser_and_anonymous(self):
        browser_report = check_auth(
            browser_cookies="Firefox:IG-Alt",
            skip_binary_check=True,
            running_processes=[],
        )
        self.assertEqual(browser_report["session_key"], "browser:firefox:ig-alt")

        anon_report = check_auth(
            anonymous=True,
            skip_binary_check=True,
        )
        self.assertEqual(anon_report["session_key"], "anonymous")

    def test_min_cookie_hours_threshold_fail_and_pass(self):
        stale_exp = int(self.fixed_now + 18.5 * 3600)
        stale_path = _write_netscape_cookies(self.tmp.name, session_exp=stale_exp, ds_user_id="123456789")

        failed = check_auth(
            cookies_file=stale_path,
            skip_binary_check=True,
            now_ts=self.fixed_now,
            min_cookie_hours=48.0,
        )
        self.assertFalse(failed["is_valid"])
        self.assertIn(
            "Instagram 'sessionid' expires in 18.5h (minimum required: 48h).",
            failed["errors"],
        )

        fresh_exp = int(self.fixed_now + 48.5 * 3600)
        fresh_path = _write_netscape_cookies(
            self.tmp.name,
            session_exp=fresh_exp,
            ds_user_id="123456789",
            filename="fresh.txt",
        )
        passed = check_auth(
            cookies_file=fresh_path,
            skip_binary_check=True,
            now_ts=self.fixed_now,
            min_cookie_hours=48.0,
        )
        self.assertTrue(passed["is_valid"])
        self.assertEqual(passed["errors"], [])

    def test_cli_min_cookie_hours_json_output(self):
        exp_ts = int(self.fixed_now + 12.0 * 3600)
        cookie_path = _write_netscape_cookies(self.tmp.name, session_exp=exp_ts, ds_user_id="987654321")

        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = main(
                [
                    "--cookies",
                    cookie_path,
                    "--min-cookie-hours",
                    "48",
                    "--skip-binary-check",
                    "--json",
                ]
            )
        self.assertEqual(rc, 0)
        payload = json.loads(buf.getvalue())
        self.assertFalse(payload["is_valid"])
        self.assertEqual(payload["session_key"], "uid:987654321")
        self.assertEqual(payload["ds_user_id"], "987654321")
        self.assertEqual(payload["ds_user_id_masked"], "9876****21")
        self.assertIsNotNone(payload["cookie_expires_in_hours"])


if __name__ == "__main__":
    unittest.main()
