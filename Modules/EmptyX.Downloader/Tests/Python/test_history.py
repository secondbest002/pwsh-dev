#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/history.py (F-05).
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

_TEST_APPDATA = tempfile.TemporaryDirectory(prefix="emptyx_hist_test_")
atexit.register(_TEST_APPDATA.cleanup)
os.environ["APPDATA"] = _TEST_APPDATA.name

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

from core.history import History  # noqa: E402


class TestHistory(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.history_file = Path(self.tmp.name) / "history.json"
        self.hist = History({"HistoryPath": str(self.history_file)})

    def test_deduplicates_by_platform_and_video_id_without_cross_platform_collision(self):
        self.hist.add({"Platform": "MissAV", "VideoId": "shared-123", "Title": "MissAV Video"})
        self.hist.add({"Platform": "Instagram", "VideoId": "shared-123", "Account": "shared-123"})
        self.assertEqual(len(self.hist.data), 2)

        # Updating same (Platform, VideoId) deduplicates instead of duplicating
        self.hist.add({
            "Platform": "Instagram",
            "VideoId": "shared-123",
            "Account": "shared-123",
            "Success": True,
            "ErrorCategory": None,
        })
        self.assertEqual(len(self.hist.data), 2)
        ig_rec = [r for r in self.hist.data if r.get("Platform") == "Instagram"][0]
        self.assertTrue(ig_rec["Success"])
        self.assertIsNone(ig_rec["ErrorCategory"])

    def test_missing_video_id_falls_back_to_account_and_never_clobbers_keyless(self):
        # Legacy record with Account but no VideoId
        self.hist.add({"Platform": "Instagram", "Account": "nasa", "Success": True})
        # Adding canonical record with VideoId == "nasa" replaces legacy Account-only record
        self.hist.add({"Platform": "Instagram", "VideoId": "nasa", "Account": "nasa", "Success": True})
        self.assertEqual(len(self.hist.data), 1)

        # Keyless records (no VideoId, Account, or Url) must not clobber each other
        self.hist.add({"Platform": "Instagram", "Note": "a"})
        self.hist.add({"Platform": "Instagram", "Note": "b"})
        self.assertEqual(len(self.hist.data), 3)

    def test_success_and_error_category_handling_in_contains(self):
        self.hist.add({
            "Platform": "Instagram",
            "VideoId": "fail_user",
            "Account": "fail_user",
            "Success": False,
            "ErrorCategory": "AUTH_REQUIRED",
        })
        self.hist.add({
            "Platform": "Instagram",
            "VideoId": "ok_user",
            "Account": "ok_user",
            "Success": True,
            "ErrorCategory": None,
        })
        self.hist.add({
            "Platform": "MissAV",
            "VideoId": "legacy_no_success",
        })

        self.assertFalse(self.hist.contains("fail_user", platform="Instagram"))
        self.assertTrue(self.hist.contains("fail_user", platform="Instagram", require_success=False))
        self.assertTrue(self.hist.contains("ok_user", platform="Instagram"))
        self.assertFalse(self.hist.contains("ok_user", platform="MissAV"))
        self.assertTrue(self.hist.contains("legacy_no_success", platform="MissAV"))

        saved = json.loads(self.history_file.read_text(encoding="utf-8"))
        fail_rec = [r for r in saved if r.get("VideoId") == "fail_user"][0]
        self.assertFalse(fail_rec["Success"])
        self.assertEqual(fail_rec["ErrorCategory"], "AUTH_REQUIRED")

    def test_reloads_when_disk_changes(self):
        self.hist.add({"Platform": "Instagram", "VideoId": "first", "Success": True})
        external = json.loads(self.history_file.read_text(encoding="utf-8"))
        external.append({"Platform": "MissAV", "VideoId": "external-999", "DownloadedAt": "2026-11-26T00:00:00"})
        self.history_file.write_text(json.dumps(external), encoding="utf-8")
        # Bump mtime explicitly to avoid filesystem timestamp granularity flakiness
        stat = self.history_file.stat()
        os.utime(self.history_file, ns=(stat.st_atime_ns, stat.st_mtime_ns + 5_000_000_000))

        self.assertTrue(self.hist.contains("external-999", platform="MissAV"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
