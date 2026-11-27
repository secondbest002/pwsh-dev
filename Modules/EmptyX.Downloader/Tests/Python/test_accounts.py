#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/accounts.py (IMP-03).
"""

import atexit
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

_TEST_APPDATA = tempfile.TemporaryDirectory(prefix="emptyx_acct_test_")
atexit.register(_TEST_APPDATA.cleanup)
os.environ["APPDATA"] = _TEST_APPDATA.name

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

from core.accounts import AccountStore  # noqa: E402


class TestAccounts(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.accounts_file = Path(self.tmp.name) / "EmptyX" / "Downloader" / "accounts.json"
        self.store = AccountStore(path=self.accounts_file)

    def test_tracks_new_identity_and_detects_rename_preserving_aliases(self):
        ident1, old1 = self.store.record_identity("123456789", "@Old_Handle", seen_at="2026-11-26T10:00:00Z")
        self.assertIsNone(old1)
        self.assertEqual(ident1.user_id, "123456789")
        self.assertEqual(ident1.current_username, "Old_Handle")
        self.assertEqual(ident1.aliases, [])

        # Same handle (different case) does not create duplicate alias
        ident2, old2 = self.store.record_identity("123456789", "old_handle", seen_at="2026-11-26T11:00:00Z")
        self.assertIsNone(old2)
        self.assertEqual(ident2.aliases, [])

        # Renamed handle preserves previous handle in aliases
        ident3, old3 = self.store.record_identity("123456789", "new_handle", seen_at="2026-11-27T01:00:00Z")
        self.assertEqual(old3, "old_handle")
        self.assertEqual(ident3.current_username, "new_handle")
        self.assertEqual(ident3.aliases, ["old_handle"])

        # Persists cleanly on disk
        reloaded = AccountStore(path=self.accounts_file)
        found_by_new = reloaded.find_by_username("NEW_HANDLE")
        found_by_alias = reloaded.find_by_username("old_handle")
        self.assertIsNotNone(found_by_new)
        self.assertIsNotNone(found_by_alias)
        self.assertEqual(found_by_alias.user_id, "123456789")
        self.assertEqual(found_by_alias.current_username, "new_handle")

    def test_corrupt_accounts_json_recovers_cleanly(self):
        self.accounts_file.parent.mkdir(parents=True, exist_ok=True)
        self.accounts_file.write_text("{not valid json", encoding="utf-8")
        store = AccountStore(path=self.accounts_file)
        self.assertEqual(store.all(), [])
        ident, _ = store.record_identity("999", "nasa")
        self.assertEqual(ident.current_username, "nasa")
        raw = json.loads(self.accounts_file.read_text(encoding="utf-8"))
        self.assertIn("999", raw)


if __name__ == "__main__":
    unittest.main(verbosity=2)
