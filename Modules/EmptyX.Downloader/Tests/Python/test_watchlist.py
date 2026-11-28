#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/watchlist.py (IMP-10 backend).
"""

import atexit
from datetime import datetime, timedelta, timezone
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

_TEST_APPDATA = tempfile.TemporaryDirectory(prefix="emptyx_wl_test_")
atexit.register(_TEST_APPDATA.cleanup)
os.environ["APPDATA"] = _TEST_APPDATA.name

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

import core.watchlist as watchlist_mod  # noqa: E402


class TestWatchlist(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.wl_path = Path(self.tmp.name) / "ig_watchlist.json"
        now = datetime.now(timezone.utc)
        fresh_ts = (now - timedelta(hours=2)).strftime("%Y-%m-%dT%H:%M:%SZ")
        stale_ts = (now - timedelta(hours=48)).strftime("%Y-%m-%dT%H:%M:%SZ")
        self.seed = {
            "defaults": {
                "content_types": ["posts", "reels"],
                "smart_update": True,
                "account_delay": 7.5,
            },
            "accounts": [
                {
                    "username": "daily_never_synced",
                    "user_id": "101",
                    "content_types": ["posts", "stories"],
                    "enabled": True,
                    "tags": ["daily", "priority"],
                    "last_synced_at": None,
                },
                {
                    "username": "daily_stale",
                    "user_id": "102",
                    "content_types": None,
                    "enabled": True,
                    "tags": ["Daily"],
                    "last_synced_at": stale_ts,
                },
                {
                    "username": "daily_fresh",
                    "user_id": "103",
                    "content_types": ["reels"],
                    "enabled": True,
                    "tags": ["daily"],
                    "last_synced_at": fresh_ts,
                },
                {
                    "username": "disabled_acct",
                    "user_id": "104",
                    "content_types": ["posts"],
                    "enabled": False,
                    "tags": ["daily"],
                    "last_synced_at": None,
                },
                {
                    "username": "weekly_acct",
                    "user_id": "105",
                    "content_types": ["posts"],
                    "enabled": True,
                    "tags": ["weekly"],
                    "last_synced_at": None,
                },
            ],
        }
        self.wl_path.write_text(json.dumps(self.seed, indent=2), encoding="utf-8")

    def test_select_filters_enabled_tags_staleness_and_resolves_defaults(self):
        sel = watchlist_mod.select_accounts(
            path=self.wl_path,
            tags=["daily"],
            only_stale_hours=24,
        )
        self.assertTrue(sel["exists"])
        usernames = [a["username"] for a in sel["accounts"]]
        self.assertEqual(usernames, ["daily_never_synced", "daily_stale"])

        # Inherited defaults applied when entry content_types is None
        stale_entry = sel["accounts"][1]
        self.assertEqual(stale_entry["content_types"], ["posts", "reels"])
        self.assertTrue(stale_entry["smart_update"])
        self.assertEqual(stale_entry["account_delay"], 7.5)

        # Explicit entry content_types preserved
        never_entry = sel["accounts"][0]
        self.assertEqual(never_entry["content_types"], ["posts", "stories"])

    def test_mark_synced_updates_only_target_account_on_success(self):
        before = json.loads(self.wl_path.read_text(encoding="utf-8"))
        self.assertIsNone(before["accounts"][0]["last_synced_at"])

        updated = watchlist_mod.mark_synced(
            username="daily_never_synced",
            path=self.wl_path,
            user_id="101999",
            synced_at="2026-11-27T06:00:00Z",
        )
        self.assertTrue(updated["updated"])
        self.assertEqual(updated["last_synced_at"], "2026-11-27T06:00:00Z")

        after = json.loads(self.wl_path.read_text(encoding="utf-8"))
        self.assertEqual(after["accounts"][0]["last_synced_at"], "2026-11-27T06:00:00Z")
        self.assertEqual(after["accounts"][0]["user_id"], "101999")
        # Other accounts untouched
        self.assertEqual(after["accounts"][2]["last_synced_at"], self.seed["accounts"][2]["last_synced_at"])
        self.assertIsNone(after["accounts"][4]["last_synced_at"])

    def test_cli_select_and_mark_synced_and_missing_file(self):
        out = io.StringIO()
        with mock.patch("sys.stdout", out):
            rc = watchlist_mod.main(["select", "--path", str(self.wl_path), "--tags", "weekly"])
        self.assertEqual(rc, 0)
        payload = json.loads(out.getvalue())
        self.assertEqual(payload["matched_count"], 1)
        self.assertEqual(payload["accounts"][0]["username"], "weekly_acct")

        out2 = io.StringIO()
        with mock.patch("sys.stdout", out2):
            rc2 = watchlist_mod.main(["mark-synced", "--path", str(self.wl_path), "--username", "nonexistent"])
        self.assertEqual(rc2, 1)

        missing = Path(self.tmp.name) / "missing_wl.json"
        out3 = io.StringIO()
        with mock.patch("sys.stdout", out3):
            rc3 = watchlist_mod.main(["select", "--path", str(missing)])
        self.assertEqual(rc3, 0)
        payload3 = json.loads(out3.getvalue())
        self.assertFalse(payload3["exists"])
        self.assertEqual(payload3["accounts"], [])

    def test_schema_error_fields_default_for_legacy_entries(self):
        sel = watchlist_mod.select_accounts(path=self.wl_path)
        self.assertTrue(sel["exists"])
        for acct in sel["accounts"]:
            self.assertIsNone(acct["last_error_category"])
            self.assertIsNone(acct["last_error_at"])
            self.assertEqual(acct["consecutive_failures"], 0)

    def test_select_orders_oldest_first_with_never_synced_first_and_username_tiebreak(self):
        queue_path = Path(self.tmp.name) / "queue_wl.json"
        seed = {
            "defaults": {"content_types": ["posts"], "smart_update": True, "account_delay": 5.0},
            "accounts": [
                {"username": "acct_newest", "enabled": True, "last_synced_at": "2026-11-26T12:00:00Z"},
                {"username": "acct_z_never", "enabled": True, "last_synced_at": None},
                {"username": "acct_oldest", "enabled": True, "last_synced_at": "2026-11-20T00:00:00Z"},
                {"username": "acct_tie_b", "enabled": True, "last_synced_at": "2026-11-22T00:00:00Z"},
                {"username": "acct_a_never", "enabled": True, "last_synced_at": None},
                {"username": "acct_tie_a", "enabled": True, "last_synced_at": "2026-11-22T08:00:00+08:00"},
            ],
        }
        queue_path.write_text(json.dumps(seed, indent=2), encoding="utf-8")

        sel = watchlist_mod.select_accounts(path=queue_path)
        ordered = [a["username"] for a in sel["accounts"]]
        self.assertEqual(
            ordered,
            ["acct_a_never", "acct_z_never", "acct_oldest", "acct_tie_a", "acct_tie_b", "acct_newest"],
        )

    def test_select_auto_skips_terminal_errors_unless_include_errored(self):
        err_path = Path(self.tmp.name) / "err_wl.json"
        seed = {
            "defaults": {"content_types": ["posts"], "smart_update": True, "account_delay": 5.0},
            "accounts": [
                {"username": "ok_acct", "enabled": True, "last_synced_at": None},
                {
                    "username": "priv_acct",
                    "enabled": True,
                    "last_synced_at": None,
                    "last_error_category": "PRIVATE_ACCOUNT",
                    "last_error_at": "2026-11-26T00:00:00Z",
                    "consecutive_failures": 1,
                },
                {
                    "username": "missing_acct",
                    "enabled": True,
                    "last_synced_at": None,
                    "last_error_category": "NOT_FOUND",
                    "last_error_at": "2026-11-26T00:00:00Z",
                    "consecutive_failures": 1,
                },
                {
                    "username": "ratelimit_acct",
                    "enabled": True,
                    "last_synced_at": None,
                    "last_error_category": "RATE_LIMITED",
                    "last_error_at": "2026-11-26T00:00:00Z",
                    "consecutive_failures": 2,
                },
            ],
        }
        err_path.write_text(json.dumps(seed, indent=2), encoding="utf-8")

        sel_default = watchlist_mod.select_accounts(path=err_path)
        self.assertEqual([a["username"] for a in sel_default["accounts"]], ["ok_acct", "ratelimit_acct"])
        self.assertEqual(sel_default["skipped_errored_count"], 2)

        out = io.StringIO()
        with mock.patch("sys.stdout", out):
            rc = watchlist_mod.main(["select", "--path", str(err_path), "--include-errored", "--json"])
        self.assertEqual(rc, 0)
        payload = json.loads(out.getvalue())
        self.assertEqual(
            [a["username"] for a in payload["accounts"]],
            ["missing_acct", "ok_acct", "priv_acct", "ratelimit_acct"],
        )
        self.assertEqual(payload["skipped_errored_count"], 0)

    def test_mark_failed_increments_and_mark_synced_clears_error_state(self):
        res1 = watchlist_mod.mark_failed(
            username="daily_stale",
            error_category="RATE_LIMITED",
            path=self.wl_path,
            failed_at="2026-11-27T01:00:00Z",
        )
        self.assertTrue(res1["updated"])
        self.assertEqual(res1["consecutive_failures"], 1)
        self.assertEqual(res1["last_error_category"], "RATE_LIMITED")

        out = io.StringIO()
        with mock.patch("sys.stdout", out):
            rc = watchlist_mod.main([
                "mark-failed",
                "--path", str(self.wl_path),
                "--username", "daily_stale",
                "--error-category", "NOT_FOUND",
                "--timestamp", "2026-11-27T02:00:00Z",
            ])
        self.assertEqual(rc, 0)
        cli_res = json.loads(out.getvalue())
        self.assertEqual(cli_res["consecutive_failures"], 2)
        self.assertEqual(cli_res["last_error_category"], "NOT_FOUND")
        self.assertEqual(cli_res["last_error_at"], "2026-11-27T02:00:00Z")

        # Auto-skipped while errored (even when include_errored=False)
        sel_before = watchlist_mod.select_accounts(path=self.wl_path, tags=["daily"], only_stale_hours=24)
        self.assertEqual([a["username"] for a in sel_before["accounts"]], ["daily_never_synced"])
        self.assertEqual(sel_before["skipped_errored_count"], 1)

        # Subsequent mark_synced clears error state
        watchlist_mod.mark_synced("daily_stale", path=self.wl_path, synced_at="2026-11-27T03:00:00Z")
        after = json.loads(self.wl_path.read_text(encoding="utf-8"))
        stale_raw = next(a for a in after["accounts"] if a["username"] == "daily_stale")
        self.assertIsNone(stale_raw["last_error_category"])
        self.assertIsNone(stale_raw["last_error_at"])
        self.assertEqual(stale_raw["consecutive_failures"], 0)

    def test_enable_disable_resets_errors_and_remove_account(self):
        watchlist_mod.mark_failed(
            username="daily_fresh",
            error_category="PRIVATE_ACCOUNT",
            path=self.wl_path,
            failed_at="2026-11-27T01:00:00Z",
        )

        out_dis = io.StringIO()
        with mock.patch("sys.stdout", out_dis):
            rc_dis = watchlist_mod.main(["disable", "--path", str(self.wl_path), "--username", "Daily_Fresh"])
        self.assertEqual(rc_dis, 0)
        dis_res = json.loads(out_dis.getvalue())
        self.assertFalse(dis_res["enabled"])
        self.assertEqual(dis_res["entry"]["last_error_category"], "PRIVATE_ACCOUNT")

        out_en = io.StringIO()
        with mock.patch("sys.stdout", out_en):
            rc_en = watchlist_mod.main(["enable", "--path", str(self.wl_path), "--username", "daily_fresh"])
        self.assertEqual(rc_en, 0)
        en_res = json.loads(out_en.getvalue())
        self.assertTrue(en_res["enabled"])
        self.assertIsNone(en_res["entry"]["last_error_category"])
        self.assertIsNone(en_res["entry"]["last_error_at"])
        self.assertEqual(en_res["entry"]["consecutive_failures"], 0)

        out_rm = io.StringIO()
        with mock.patch("sys.stdout", out_rm):
            rc_rm = watchlist_mod.main(["remove", "--path", str(self.wl_path), "--username", "WEEKLY_ACCT"])
        self.assertEqual(rc_rm, 0)
        self.assertTrue(json.loads(out_rm.getvalue())["removed"])

        out_rm_missing = io.StringIO()
        with mock.patch("sys.stdout", out_rm_missing):
            rc_missing = watchlist_mod.main(["remove", "--path", str(self.wl_path), "--username", "ghost_user"])
        self.assertEqual(rc_missing, 1)
        self.assertFalse(json.loads(out_rm_missing.getvalue())["removed"])

    def test_import_followings_deduplicates_defaults_disabled_and_supports_file_and_fetcher(self):
        fetched_calls = []

        def _fake_fetcher(source_user, cookies_file=None, browser_cookies=None, limit=0):
            fetched_calls.append((source_user, cookies_file, browser_cookies, limit))
            return ["@Daily_Stale", "new_creator_one", "NEW_CREATOR_ONE", "@new_creator_two"]

        res = watchlist_mod.import_followings(
            path=self.wl_path,
            source_user="curator_acct",
            tags=["curated"],
            limit=10,
            browser_cookies="firefox:ig-archive",
            fetcher=_fake_fetcher,
        )
        self.assertEqual(fetched_calls, [("curator_acct", None, "firefox:ig-archive", 10)])
        self.assertEqual(res["imported_count"], 2)
        self.assertEqual(res["skipped_existing_count"], 2)
        self.assertEqual(res["imported_usernames"], ["new_creator_one", "new_creator_two"])

        cfg_data = json.loads(self.wl_path.read_text(encoding="utf-8"))
        # Existing daily_stale preserved without overwriting enabled or last_synced_at
        stale = next(a for a in cfg_data["accounts"] if a["username"] == "daily_stale")
        self.assertTrue(stale["enabled"])
        self.assertEqual(stale["last_synced_at"], self.seed["accounts"][1]["last_synced_at"])

        imported_one = next(a for a in cfg_data["accounts"] if a["username"] == "new_creator_one")
        self.assertFalse(imported_one["enabled"])
        self.assertEqual(imported_one["tags"], ["curated"])
        self.assertIsNone(imported_one["content_types"])

        # CLI --from-file test (text file with comments + blank lines)
        from_file = Path(self.tmp.name) / "followings.txt"
        from_file.write_text("# comment\n@new_creator_two\nfile_creator_three\n", encoding="utf-8")
        out_cli = io.StringIO()
        with mock.patch("sys.stdout", out_cli):
            rc = watchlist_mod.main([
                "import-followings",
                "--path", str(self.wl_path),
                "--from-file", str(from_file),
                "--tags", "batch",
                "--enable-imported",
                "--json",
            ])
        self.assertEqual(rc, 0)
        cli_payload = json.loads(out_cli.getvalue())
        self.assertEqual(cli_payload["imported_count"], 1)
        self.assertEqual(cli_payload["skipped_existing_count"], 1)
        self.assertEqual(cli_payload["imported_usernames"], ["file_creator_three"])

        cfg_after_cli = json.loads(self.wl_path.read_text(encoding="utf-8"))
        three = next(a for a in cfg_after_cli["accounts"] if a["username"] == "file_creator_three")
        self.assertTrue(three["enabled"])
        self.assertEqual(three["tags"], ["batch"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
