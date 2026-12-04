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

    def test_w2_a4_dynamic_viewport_windowing_beyond_20_entries(self):
        import io
        import lg_tui
        from rich.console import Console

        with tempfile.TemporaryDirectory() as tmp:
            app = lg_tui.LeakGalleryTUIApp(
                output_dir=Path(tmp),
                watchlist_path=Path(tmp) / "lg_watchlist.json",
                archive_path=Path(tmp) / "lg_archive.sqlite",
            )
            for i in range(35):
                app.add_creator_entry(f"creator_{i:02d}")
            app.cursor = 25

            console = Console(file=io.StringIO(), width=100, height=28, force_terminal=False, record=True)
            console.print(app.build_layout(terminal_height=28))
            rendered = console.export_text()
            self.assertIn("creator_25", rendered)
            self.assertIn("of 35", rendered)

    def test_w2_a4_rich_markup_escaping_in_logs_and_dynamic_fields(self):
        import io
        import lg_tui
        from rich.console import Console

        with tempfile.TemporaryDirectory() as tmp:
            app = lg_tui.LeakGalleryTUIApp(
                output_dir=Path(tmp),
                watchlist_path=Path(tmp) / "lg_watchlist.json",
                archive_path=Path(tmp) / "lg_archive.sqlite",
            )
            app.entries = [{"creator": "[bad[creator", "enabled": True, "last_synced_at": "[ts[bad", "tags": ["[t[1"]}]
            app.filter_text = "[bad"
            app.add_mode = True
            app.add_text = "[add[bad"
            app.log("[invalid[markup")

            console = Console(file=io.StringIO(), width=100, height=30, force_terminal=False, record=True)
            console.print(app.build_layout())
            rendered = console.export_text()
            self.assertIn("[invalid[markup", rendered)
            self.assertIn("[bad[creator", rendered)

    def test_w2_f2_async_search_tab_stale_seq_and_add_to_watchlist(self):
        import threading
        import lg_tui
        import leakgallery_engine as lg

        with tempfile.TemporaryDirectory() as tmp:
            app = lg_tui.LeakGalleryTUIApp(
                output_dir=Path(tmp),
                watchlist_path=Path(tmp) / "lg_watchlist.json",
                archive_path=Path(tmp) / "lg_archive.sqlite",
            )
            app.handle_key("4")
            self.assertEqual(app.active_tab, "search")

            # Enter search input mode with '/' and submit query
            app.handle_key("/")
            self.assertTrue(app.search_input_mode)
            for ch in "alice":
                app.handle_key(ch)

            gate = threading.Event()
            call_count = {"n": 0}

            def fake_search(self_client, query, max_pages=3):
                call_count["n"] += 1
                if query == "slow_old":
                    gate.wait(timeout=2.0)
                    return [{"creator": "stale_creator", "total_items": 1, "photos": 1, "videos": 0, "top_likes": 1}]
                return [
                    {"creator": "alice_one", "total_items": 12, "photos": 8, "videos": 4, "top_likes": 500},
                    {"creator": "alice_two", "total_items": 5, "photos": 5, "videos": 0, "top_likes": 120},
                ]

            with mock.patch.object(lg.LeakGalleryClient, "search_creators", fake_search):
                # Trigger stale slow search first, then newer fast search via Enter
                app.start_search_worker("slow_old")
                app.search_query = "alice"
                app.handle_key("ENTER")
                deadline = time.time() + 5.0
                while app.search_loading and time.time() < deadline:
                    time.sleep(0.02)
                gate.set()
                time.sleep(0.05)

            self.assertEqual([r["creator"] for r in app.search_results], ["alice_one", "alice_two"])

            # Navigate down and add highlighted creator to watchlist with 'a'
            app.handle_key("DOWN")
            self.assertEqual(app.search_cursor, 1)
            app.handle_key("a")
            self.assertIn("alice_two", [e["creator"] for e in app.entries])


if __name__ == "__main__":
    unittest.main()
