import json
import sys
import tempfile
import unittest
from pathlib import Path

MODULE_ROOT = Path(__file__).resolve().parents[2]
LG_DIR = MODULE_ROOT / "Private" / "Engines" / "LeakGallery"
if str(LG_DIR) not in sys.path:
    sys.path.insert(0, str(LG_DIR))


class TestLGWatchlist(unittest.TestCase):
    def test_add_list_enable_disable_remove_and_tags(self):
        import lg_watchlist as w

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lg_watchlist.json"
            w.add_creator(path, "arikytsya", media_type="Videos", tags=["favorites"])
            w.add_creator(path, "@bob", media_type="All", tags=["vip"])

            data = w.load_watchlist(path)
            self.assertEqual(data["schema_version"], 1)
            self.assertEqual(len(data["entries"]), 2)
            creators = [e["creator"] for e in data["entries"]]
            self.assertEqual(creators, ["arikytsya", "bob"])

            w.set_enabled(path, "bob", False)
            selected = w.select_creators(path)
            self.assertEqual([e["creator"] for e in selected], ["arikytsya"])

            w.set_enabled(path, "bob", True)
            tagged = w.select_creators(path, tags=["vip"])
            self.assertEqual([e["creator"] for e in tagged], ["bob"])

            removed = w.remove_creator(path, "bob")
            self.assertTrue(removed)
            self.assertEqual(len(w.load_watchlist(path)["entries"]), 1)

    def test_oldest_first_ordering_and_sync_error_tracking(self):
        import lg_watchlist as w

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lg_watchlist.json"
            w.add_creator(path, "charlie")
            w.add_creator(path, "alice")
            w.add_creator(path, "bob")

            w.mark_synced(path, "alice", item_count=12, synced_at="2026-11-28T05:00:00Z")
            w.mark_synced(path, "bob", item_count=5, synced_at="2026-11-27T05:00:00Z")

            ordered = [e["creator"] for e in w.select_creators(path)]
            # Never-synced first ('charlie'), then oldest ('bob'), then newest ('alice')
            self.assertEqual(ordered, ["charlie", "bob", "alice"])

            limited = w.select_creators(path, max_accounts=2)
            self.assertEqual([e["creator"] for e in limited], ["charlie", "bob"])

            w.mark_failed(path, "charlie", "HTTP 429")
            entry = [e for e in w.load_watchlist(path)["entries"] if e["creator"] == "charlie"][0]
            self.assertEqual(entry["consecutive_errors"], 1)
            self.assertEqual(entry["last_error"], "HTTP 429")

            w.mark_synced(path, "charlie", item_count=3)
            entry = [e for e in w.load_watchlist(path)["entries"] if e["creator"] == "charlie"][0]
            self.assertEqual(entry["consecutive_errors"], 0)
            self.assertIsNone(entry["last_error"])

    def test_import_file_skips_comments_and_duplicates(self):
        import lg_watchlist as w

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lg_watchlist.json"
            txt = Path(tmp) / "creators.txt"
            txt.write_text("# comment\n@alice\nbob\nalice\n\n", encoding="utf-8")

            added = w.import_file(path, txt, tags=["imported"])
            self.assertEqual(added, 2)
            entries = w.load_watchlist(path)["entries"]
            self.assertEqual([e["creator"] for e in entries], ["alice", "bob"])
            self.assertEqual(entries[0]["tags"], ["imported"])


if __name__ == "__main__":
    unittest.main()
