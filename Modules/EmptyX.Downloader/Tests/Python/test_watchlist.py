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


if __name__ == "__main__":
    unittest.main(verbosity=2)
