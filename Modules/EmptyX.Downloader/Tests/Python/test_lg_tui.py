import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

MODULE_ROOT = Path(__file__).resolve().parents[2]
LG_DIR = MODULE_ROOT / "Private" / "Engines" / "LeakGallery"
TUI_SCRIPT = LG_DIR / "lg_tui.py"
if str(LG_DIR) not in sys.path:
    sys.path.insert(0, str(LG_DIR))


class TestLeakGalleryTUI(unittest.TestCase):
    def test_headless_ci_mode_exits_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            wl_path = Path(tmp) / "lg_watchlist.json"
            arc_path = Path(tmp) / "lg_archive.sqlite"
            proc = subprocess.run(
                [
                    sys.executable,
                    str(TUI_SCRIPT),
                    "--test-headless",
                    "--watchlist", str(wl_path),
                    "--archive", str(arc_path),
                    "--output", tmp,
                ],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=30,
            )
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}\nstdout: {proc.stdout}")

    def test_state_transitions_and_key_handling(self):
        import lg_tui

        with tempfile.TemporaryDirectory() as tmp:
            app = lg_tui.LeakGalleryTUIApp(
                output_dir=Path(tmp),
                watchlist_path=Path(tmp) / "lg_watchlist.json",
                archive_path=Path(tmp) / "lg_archive.sqlite",
            )
            # Switch tabs 1..4
            app.handle_key("2")
            self.assertEqual(app.active_tab, "trending")
            app.handle_key("3")
            self.assertEqual(app.active_tab, "most-liked")
            app.handle_key("4")
            self.assertEqual(app.active_tab, "search")
            app.handle_key("1")
            self.assertEqual(app.active_tab, "watchlist")

            # Add creator via helper and toggle selection/filters
            app.add_creator_entry("arikytsya")
            self.assertEqual(len(app.filtered_entries()), 1)
            app.handle_key(" ")
            self.assertIn("arikytsya", app.selected_creators)

            # Toggle smart_update & split_by_type
            orig_smart = app.smart_update
            app.handle_key("s")
            self.assertNotEqual(app.smart_update, orig_smart)
            orig_split = app.split_by_type
            app.handle_key("p")
            self.assertNotEqual(app.split_by_type, orig_split)

            # Render layout cleanly without raising
            layout = app.build_layout()
            self.assertIsNotNone(layout)

    def test_headless_mode_does_not_pollute_appdata_watchlist(self):
        with tempfile.TemporaryDirectory() as fake_appdata:
            env = dict(os.environ)
            env["APPDATA"] = fake_appdata
            proc = subprocess.run(
                [sys.executable, str(TUI_SCRIPT), "--test-headless"],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                env=env,
                timeout=30,
            )
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}")
            polluted = Path(fake_appdata) / "EmptyX" / "Downloader" / "lg_watchlist.json"
            self.assertFalse(polluted.exists())

    def test_add_mode_trending_period_cycle_and_post_worker(self):
        import lg_tui
        import leakgallery_engine as lg

        with tempfile.TemporaryDirectory() as tmp:
            app = lg_tui.LeakGalleryTUIApp(
                output_dir=Path(tmp),
                watchlist_path=Path(tmp) / "lg_watchlist.json",
                archive_path=Path(tmp) / "lg_archive.sqlite",
            )
            # 'a' add creator mode + Esc cancel + Enter commit
            app.handle_key("a")
            self.assertTrue(app.add_mode)
            for ch in "skip_me":
                app.handle_key(ch)
            app.handle_key("\x1b")
            self.assertFalse(app.add_mode)
            self.assertEqual(app.entries, [])

            app.handle_key("a")
            for ch in "new_creator":
                app.handle_key(ch)
            app.handle_key("\r")
            self.assertFalse(app.add_mode)
            self.assertEqual([e["creator"] for e in app.entries], ["new_creator"])

            # 'd' trending period cycling
            app.handle_key("2")
            self.assertEqual(app.trending_period, "Week")
            app.handle_key("d")
            self.assertEqual(app.trending_period, "Month")
            app.handle_key("d")
            self.assertEqual(app.trending_period, "Day")

            # Worker routes single post URL via fetch_single_post and keeps progress_total exact
            app.handle_key("4")
            app.filter_text = "https://leakgallery.com/alice/777"
            post_items = [{"id": "777", "creator": "alice", "url": "https://cdn.leakgallery.com/content/1/x.jpg", "is_video": False}]
            with mock.patch.object(lg.LeakGalleryClient, "fetch_single_post", return_value=post_items) as mock_post:
                with mock.patch.object(lg, "download_single_item", return_value=(True, 128, str(Path(tmp) / "x.jpg"), None)):
                    app.handle_key("r")
                    deadline = time.time() + 5.0
                    while app.is_running and time.time() < deadline:
                        time.sleep(0.02)
            mock_post.assert_called_once_with(creator="alice", post_id="777")
            self.assertEqual(app.progress_total, 1)
            self.assertEqual(app.progress_done, 1)


if __name__ == "__main__":
    unittest.main()
