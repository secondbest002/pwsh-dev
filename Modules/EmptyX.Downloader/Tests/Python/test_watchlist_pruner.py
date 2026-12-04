import json
import sys
import tempfile
import unittest
from pathlib import Path

MODULE_ROOT = Path(__file__).resolve().parents[2]
PY_CORE_ROOT = MODULE_ROOT / "Private" / "Resources" / "Python"
LG_DIR = MODULE_ROOT / "Private" / "Engines" / "LeakGallery"

for p in (PY_CORE_ROOT, LG_DIR):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))


class TestWatchlistPruner(unittest.TestCase):
    def test_instagram_audit_and_prune_with_username_reconciliation(self):
        from core import watchlist as ig_wl

        with tempfile.TemporaryDirectory() as tmp:
            wl_path = Path(tmp) / "ig_watchlist.json"
            accounts_path = Path(tmp) / "accounts.json"

            wl_data = {
                "version": 1,
                "accounts": [
                    {"username": "healthy_user", "enabled": True, "consecutive_failures": 0},
                    {"username": "dead_user", "enabled": True, "consecutive_failures": 4, "last_error_category": "NETWORK_ERROR"},
                    {"username": "private_user", "enabled": True, "consecutive_failures": 1, "last_error_category": "PRIVATE_ACCOUNT"},
                    {"username": "old_handle", "user_id": "998877", "enabled": True, "consecutive_failures": 0},
                ],
            }
            wl_path.write_text(json.dumps(wl_data, indent=2), encoding="utf-8")
            accounts_path.write_text(json.dumps({"998877": {"username": "new_handle"}}), encoding="utf-8")

            audit = ig_wl.audit_watchlist(wl_path, max_failures=3, accounts_path=accounts_path)
            flagged_names = sorted([e["username"] for e in audit["flagged"]])
            self.assertEqual(flagged_names, ["dead_user", "private_user"])
            self.assertEqual(len(audit["renames"]), 1)
            self.assertEqual(audit["renames"][0]["old_username"], "old_handle")
            self.assertEqual(audit["renames"][0]["new_username"], "new_handle")

            # Dry run leaves file untouched
            dry = ig_wl.prune_watchlist(wl_path, max_failures=3, remove=False, dry_run=True, accounts_path=accounts_path)
            self.assertTrue(dry["dry_run"])
            self.assertEqual(dry["affected_count"], 2)
            cfg_after_dry, _ = ig_wl.load_watchlist(wl_path)
            by_name_dry = {a.username: a for a in cfg_after_dry.accounts}
            self.assertTrue(by_name_dry["dead_user"].enabled)
            self.assertIn("old_handle", by_name_dry)

            # Disable mode disables flagged entries & reconciles renames
            res_disable = ig_wl.prune_watchlist(wl_path, max_failures=3, remove=False, dry_run=False, accounts_path=accounts_path)
            self.assertEqual(res_disable["disabled_count"], 2)
            self.assertEqual(res_disable["renamed_count"], 1)
            cfg_after_dis, _ = ig_wl.load_watchlist(wl_path)
            by_name_dis = {a.username: a for a in cfg_after_dis.accounts}
            self.assertFalse(by_name_dis["dead_user"].enabled)
            self.assertFalse(by_name_dis["private_user"].enabled)
            self.assertTrue(by_name_dis["healthy_user"].enabled)
            self.assertIn("new_handle", by_name_dis)

            # Delete mode removes flagged entries completely
            res_del = ig_wl.prune_watchlist(wl_path, max_failures=3, remove=True, dry_run=False, accounts_path=accounts_path)
            self.assertEqual(res_del["removed_count"], 2)
            cfg_after_del, _ = ig_wl.load_watchlist(wl_path)
            remaining = sorted([a.username for a in cfg_after_del.accounts])
            self.assertEqual(remaining, ["healthy_user", "new_handle"])

    def test_leakgallery_audit_and_prune(self):
        import lg_watchlist as lg_wl

        with tempfile.TemporaryDirectory() as tmp:
            wl_path = Path(tmp) / "lg_watchlist.json"
            store = {
                "schema_version": 1,
                "entries": [
                    {"creator": "good_creator", "enabled": True, "consecutive_errors": 0, "last_error": None},
                    {"creator": "failing_creator", "enabled": True, "consecutive_errors": 3, "last_error": "timeout"},
                    {"creator": "gone_creator", "enabled": True, "consecutive_errors": 1, "last_error": "HTTP 404 Not Found"},
                ],
            }
            wl_path.write_text(json.dumps(store, indent=2), encoding="utf-8")

            audit = lg_wl.audit_watchlist(wl_path, max_failures=3)
            flagged = sorted([e["creator"] for e in audit["flagged"]])
            self.assertEqual(flagged, ["failing_creator", "gone_creator"])

            # Dry run
            dry = lg_wl.prune_watchlist(wl_path, max_failures=3, remove=False, dry_run=True)
            self.assertTrue(dry["dry_run"])
            self.assertEqual(dry["affected_count"], 2)
            entries_dry = {e["creator"]: e for e in lg_wl.load_watchlist(wl_path)["entries"]}
            self.assertTrue(entries_dry["failing_creator"]["enabled"])

            # Disable
            dis = lg_wl.prune_watchlist(wl_path, max_failures=3, remove=False, dry_run=False)
            self.assertEqual(dis["disabled_count"], 2)
            entries_dis = {e["creator"]: e for e in lg_wl.load_watchlist(wl_path)["entries"]}
            self.assertFalse(entries_dis["failing_creator"]["enabled"])
            self.assertFalse(entries_dis["gone_creator"]["enabled"])
            self.assertTrue(entries_dis["good_creator"]["enabled"])

            # Remove
            rem = lg_wl.prune_watchlist(wl_path, max_failures=3, remove=True, dry_run=False)
            self.assertEqual(rem["removed_count"], 2)
            remaining = [e["creator"] for e in lg_wl.load_watchlist(wl_path)["entries"]]
            self.assertEqual(remaining, ["good_creator"])


if __name__ == "__main__":
    unittest.main()
