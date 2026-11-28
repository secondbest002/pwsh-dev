#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit & headless tests for Private/Engines/Instagram/ig_tui.py (Blueprint 03).
"""

import atexit
import io
import json
import os
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

_TEST_APPDATA = tempfile.TemporaryDirectory(prefix="emptyx_igtui_test_")
atexit.register(_TEST_APPDATA.cleanup)
os.environ["APPDATA"] = _TEST_APPDATA.name

MODULE_ROOT = Path(__file__).resolve().parent.parent.parent
PYTHON_ROOT = MODULE_ROOT / "Private" / "Resources" / "Python"
IG_ENGINE_DIR = MODULE_ROOT / "Private" / "Engines" / "Instagram"
for p in (str(PYTHON_ROOT), str(IG_ENGINE_DIR)):
    if p not in sys.path:
        sys.path.insert(0, p)

import ig_tui  # noqa: E402
from rich.console import Console  # noqa: E402


class TestInstagramTUI(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

        self.wl_path = self.root / "ig_watchlist.json"
        self.accounts_path = self.root / "accounts.json"
        self.safety_path = self.root / "safety.json"
        self.archive_path = self.root / "gallery_dl_archive.sqlite"

        self.wl_path.write_text(
            json.dumps(
                {
                    "defaults": {"content_types": ["posts", "reels"], "smart_update": True, "account_delay": 5.0},
                    "accounts": [
                        {"username": "nasa", "user_id": "528817151", "enabled": True, "tags": ["space"], "last_synced_at": "2026-11-26T00:00:00Z"},
                        {"username": "natgeo", "user_id": "787132", "enabled": True, "tags": ["nature"], "last_synced_at": None},
                        {"username": "disabled_u", "enabled": False, "tags": ["old"], "last_synced_at": None},
                        {"username": "priv_u", "enabled": True, "tags": ["daily"], "last_error_category": "PRIVATE_ACCOUNT", "consecutive_failures": 1},
                        {"username": "gone_u", "enabled": True, "tags": ["daily"], "last_error_category": "NOT_FOUND", "consecutive_failures": 2},
                    ],
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        self.accounts_path.write_text(
            json.dumps(
                {
                    "528817151": {
                        "user_id": "528817151",
                        "current_username": "nasa",
                        "aliases": ["nasa_legacy"],
                        "last_seen_at": "2026-11-26T00:00:00Z",
                    }
                }
            ),
            encoding="utf-8",
        )
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "anonymous": {
                                "Status": "Clean",
                                "Reason": None,
                                "BlockedUntil": None,
                                "DailyQuota": {"Date": "2026-11-27", "Downloaded": 12, "Limit": 500},
                            }
                        }
                    },
                }
            ),
            encoding="utf-8",
        )
        conn = sqlite3.connect(str(self.archive_path))
        try:
            conn.execute("CREATE TABLE archive (entry TEXT PRIMARY KEY)")
            conn.execute("INSERT INTO archive VALUES ('instagram_nasa_1')")
            conn.execute("INSERT INTO archive VALUES ('instagram_nasa_2')")
            conn.commit()
        finally:
            conn.close()

    def _build_state(self) -> ig_tui.IGTUIState:
        return ig_tui.IGTUIState.from_paths(
            watchlist_path=self.wl_path,
            accounts_path=self.accounts_path,
            safety_path=self.safety_path,
            archive_path=self.archive_path,
            output_dir=str(self.root / "IG"),
        )

    def test_cursor_selection_and_select_all_stale_filters_disabled_and_errored(self):
        state = self._build_state()
        self.assertEqual(len(state.entries), 5)
        self.assertEqual(state.entries[0]["archived_count"], 2)
        self.assertEqual(state.entries[0]["aliases"], ["nasa_legacy"])

        state.move_cursor(1)
        self.assertEqual(state.current_entry()["username"], "natgeo")
        state.toggle_select_current()
        self.assertIn("natgeo", state.selected_usernames)

        count = state.select_all_stale()
        self.assertEqual(count, 2)
        self.assertEqual(state.selected_usernames, {"nasa", "natgeo"})

    def test_tab_toggles_and_handle_key_dispatch_including_add_modal(self):
        state = self._build_state()
        self.assertTrue(state.active_tabs["posts"])
        self.assertFalse(state.active_tabs["stories"])

        self.assertTrue(state.handle_key("3"))
        self.assertTrue(state.active_tabs["stories"])

        self.assertTrue(state.handle_key("m"))
        self.assertFalse(state.smart_update)
        self.assertTrue(state.handle_key("v"))
        self.assertTrue(state.dry_run)

        self.assertTrue(state.handle_key("+"))
        self.assertEqual(state.modal_mode, "add_target")
        for ch in "@esa":
            self.assertTrue(state.handle_key(ch))
        self.assertTrue(state.handle_key("\r"))
        self.assertIsNone(state.modal_mode)
        self.assertTrue(any(e["username"] == "esa" for e in state.entries))

        saved = json.loads(self.wl_path.read_text(encoding="utf-8"))
        self.assertTrue(any(a["username"] == "esa" for a in saved["accounts"]))

        self.assertTrue(state.handle_key("x"))
        self.assertTrue(state.cancel_event.is_set())
        self.assertFalse(state.handle_key("q"))

    def test_run_batch_sync_updates_watchlist_and_respects_cancel_event(self):
        state = self._build_state()
        state.selected_usernames = {"nasa", "natgeo", "priv_u"}
        calls = []

        class _FakeEngine:
            def download_account(self, target, **kwargs):
                calls.append((target, kwargs.get("content_types")))
                if target == "nasa":
                    return SimpleNamespace(
                        success=True, exit_code=0, error_category="OK",
                        downloaded=3, skipped=2, simulated=0, user_id="528817151",
                    )
                if target == "natgeo":
                    # Request cancel right after natgeo finishes so priv_u is skipped cleanly
                    state.cancel_event.set()
                    return SimpleNamespace(
                        success=False, exit_code=1, error_category="NOT_FOUND",
                        downloaded=0, skipped=0, simulated=0, user_id=None,
                    )
                raise AssertionError("priv_u should not execute after cancel_event")

        summary = state.run_batch_sync(
            engine_factory=lambda: _FakeEngine(),
            sleeper=lambda _sec: None,
            jitter_fn=lambda: 0.0,
        )

        self.assertEqual([c[0] for c in calls], ["nasa", "natgeo"])
        self.assertEqual(summary["processed"], 2)
        self.assertEqual(summary["downloaded"], 3)
        self.assertEqual(summary["skipped"], 2)
        self.assertTrue(summary["cancelled"])
        self.assertFalse(state.is_running)

        wl_after = json.loads(self.wl_path.read_text(encoding="utf-8"))
        nasa_raw = next(a for a in wl_after["accounts"] if a["username"] == "nasa")
        natgeo_raw = next(a for a in wl_after["accounts"] if a["username"] == "natgeo")
        self.assertIsNotNone(nasa_raw["last_synced_at"])
        self.assertEqual(natgeo_raw["last_error_category"], "NOT_FOUND")
        self.assertEqual(natgeo_raw["consecutive_failures"], 1)

    def test_log_scrubbing_prevents_cookie_secret_leak(self):
        state = self._build_state()
        state.append_log("Cookie: sessionid=super_secret_token; ds_user_id=999")
        joined = "\n".join(state.log_lines)
        self.assertNotIn("super_secret_token", joined)
        self.assertIn("[REDACTED]", joined)

    def test_app_renders_wide_and_narrow_layouts_and_headless_mode(self):
        state = self._build_state()
        app = ig_tui.IGTUIApp(state=state)

        for width in (120, 85):
            buf = io.StringIO()
            console = Console(file=buf, record=True, width=width, height=40, no_color=True)
            layout = app.build_layout(width=width)
            console.print(layout)
            rendered = console.export_text()
            self.assertIn("Instagram TUI", rendered)
            self.assertIn("nasa", rendered)

        out = io.StringIO()
        with mock.patch("sys.stdout", out):
            rc = ig_tui.main(["--test-headless"])
        self.assertEqual(rc, 0)
        self.assertIn("HEADLESS_VERIFICATION_SUCCESS", out.getvalue())

    def test_safety_cooldown_blocks_batch_without_engine_calls(self):
        future_iso = "2099-01-01T00:00:00+00:00"
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "default": {
                                "Status": "VelocityLimit",
                                "Reason": "HTTP 429",
                                "BlockedUntil": future_iso,
                                "StrikeHistory": [],
                                "DailyQuota": {"Date": "2026-11-27", "Downloaded": 10, "Limit": 500},
                            }
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state = self._build_state()
        state.selected_usernames = {"nasa"}
        calls = []

        class _ShouldNotRunEngine:
            def download_account(self, **kwargs):
                calls.append(kwargs)
                raise AssertionError("Engine must not be called while cooldown is active")

        summary = state.run_batch_sync(engine_factory=lambda: _ShouldNotRunEngine())
        self.assertEqual(calls, [])
        self.assertEqual(summary["processed"], 0)
        self.assertFalse(state.is_running)
        self.assertTrue(any("[SAFETY_BLOCKED]" in line for line in state.log_lines))

    def test_safety_exhausted_daily_quota_blocks_batch(self):
        from datetime import datetime, timezone

        today_utc = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "default": {
                                "Status": "Clean",
                                "BlockedUntil": None,
                                "StrikeHistory": [],
                                "DailyQuota": {"Date": today_utc, "Downloaded": 500, "Limit": 500},
                            }
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state = self._build_state()
        state.selected_usernames = {"nasa"}
        calls = []

        class _ShouldNotRunEngine:
            def download_account(self, **kwargs):
                calls.append(kwargs)
                raise AssertionError("Engine must not be called when daily quota is exhausted")

        summary = state.run_batch_sync(engine_factory=lambda: _ShouldNotRunEngine())
        self.assertEqual(calls, [])
        self.assertEqual(summary["processed"], 0)
        self.assertFalse(state.is_running)
        self.assertTrue(any("[QUOTA_REACHED]" in line for line in state.log_lines))

    def test_safety_quota_commit_preserves_siblings_and_rolls_day(self):
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "MissAV": {"Status": "Clean"},
                    "Instagram": {
                        "Sessions": {
                            "other_session": {"Status": "Clean"},
                            "default": {
                                "Status": "Clean",
                                "DailyQuota": {"Date": "1999-01-01", "Downloaded": 499, "Limit": 500},
                            },
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state = self._build_state()
        state.selected_usernames = {"nasa"}

        class _OkEngine:
            def download_account(self, **_kwargs):
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="NONE",
                    downloaded=7,
                    skipped=1,
                    simulated=0,
                    user_id="528817151",
                )

        summary = state.run_batch_sync(engine_factory=lambda: _OkEngine(), jitter_fn=lambda: 0.0)
        self.assertEqual(summary["downloaded"], 7)
        self.assertEqual(state.safety_summary["downloaded_today"], 7)

        saved = json.loads(self.safety_path.read_text(encoding="utf-8"))
        self.assertEqual(saved["SchemaVersion"], 2)
        self.assertEqual(saved["MissAV"], {"Status": "Clean"})
        self.assertIn("other_session", saved["Instagram"]["Sessions"])
        self.assertEqual(saved["Instagram"]["Sessions"]["default"]["DailyQuota"]["Downloaded"], 7)

    def test_safety_rate_limited_records_strike_and_escalates_to_softban(self):
        from datetime import datetime, timedelta, timezone

        now_utc = datetime.now(timezone.utc)
        recent_1 = (now_utc - timedelta(hours=2)).isoformat()
        recent_2 = (now_utc - timedelta(hours=1)).isoformat()
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "default": {
                                "Status": "Clean",
                                "BlockedUntil": None,
                                "StrikeHistory": [
                                    {"Type": "VelocityLimit", "Timestamp": recent_1, "Reason": "429 #1"},
                                    {"Type": "VelocityLimit", "Timestamp": recent_2, "Reason": "429 #2"},
                                ],
                                "DailyQuota": {
                                    "Date": now_utc.strftime("%Y-%m-%d"),
                                    "Downloaded": 12,
                                    "Limit": 500,
                                },
                            }
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state = self._build_state()
        state.selected_usernames = {"nasa", "natgeo"}
        calls = []

        class _RateLimitEngine:
            def download_account(self, **kwargs):
                calls.append(kwargs["target"])
                return SimpleNamespace(
                    success=False,
                    exit_code=3,
                    error_category="RATE_LIMITED",
                    downloaded=0,
                    skipped=0,
                    simulated=0,
                    user_id=None,
                )

        summary = state.run_batch_sync(engine_factory=lambda: _RateLimitEngine(), jitter_fn=lambda: 0.0)
        self.assertEqual(calls, ["nasa"])
        self.assertEqual(summary["processed"], 1)
        self.assertEqual(state.safety_summary["status"], "SoftBan")
        self.assertTrue(state.safety_summary["is_blocked"])

        saved = json.loads(self.safety_path.read_text(encoding="utf-8"))
        sess = saved["Instagram"]["Sessions"]["default"]
        self.assertEqual(sess["Status"], "SoftBan")
        self.assertEqual(len(sess["StrikeHistory"]), 3)

    def test_engine_factory_exception_resets_is_running(self):
        state = self._build_state()
        state.selected_usernames = {"nasa"}
        state.is_running = True

        def _broken_factory():
            raise RuntimeError("boom in factory")

        with self.assertRaises(RuntimeError):
            state.run_batch_sync(engine_factory=_broken_factory)

        self.assertFalse(state.is_running)

    def test_cancel_event_interrupts_jitter_delay_immediately(self):
        import threading
        import time

        state = self._build_state()
        state.selected_usernames = {"nasa", "natgeo"}
        state.min_delay = 10.0
        state.max_delay = 10.0

        class _FastEngine:
            def download_account(self, **_kwargs):
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="NONE",
                    downloaded=1,
                    skipped=0,
                    simulated=0,
                    user_id=None,
                )

        def _cancel_shortly():
            time.sleep(0.08)
            state.cancel_event.set()

        t = threading.Thread(target=_cancel_shortly, daemon=True)
        t.start()
        start = time.monotonic()
        summary = state.run_batch_sync(engine_factory=lambda: _FastEngine())
        elapsed = time.monotonic() - start
        t.join(timeout=1.0)

        self.assertLess(elapsed, 1.0)
        self.assertTrue(summary["cancelled"])
        self.assertEqual(summary["processed"], 1)
        self.assertTrue(any("inter-account jitter" in line for line in state.log_lines))

    def test_query_archive_counts_bulk_avoids_substring_collisions(self):
        conn = sqlite3.connect(str(self.archive_path))
        try:
            conn.execute("INSERT INTO archive VALUES ('instagram_cesar_1')")
            conn.execute("INSERT INTO archive VALUES ('instagram_teresa_1')")
            conn.execute("INSERT INTO archive VALUES ('instagram_esa_1')")
            conn.execute("INSERT INTO archive VALUES ('instagram_999999_2')")
            conn.commit()
        finally:
            conn.close()

        counts = ig_tui._query_archive_counts_bulk(
            self.archive_path,
            [
                {"username": "esa", "user_id": "999999"},
                {"username": "nasa", "user_id": "528817151"},
            ],
        )
        self.assertEqual(counts["esa"], 2)
        self.assertEqual(counts["nasa"], 2)

    def test_toggle_enabled_and_error_reset_with_e_key(self):
        state = self._build_state()
        # Cursor index 3 is priv_u (enabled=True, last_error_category='PRIVATE_ACCOUNT')
        state.cursor_idx = 3
        self.assertEqual(state.current_entry()["username"], "priv_u")

        # First 'e' on errored account clears terminal error and keeps enabled=True
        self.assertTrue(state.handle_key("e"))
        priv_entry = state.current_entry()
        self.assertTrue(priv_entry["enabled"])
        self.assertIsNone(priv_entry["last_error_category"])
        self.assertEqual(priv_entry["consecutive_failures"], 0)

        saved = json.loads(self.wl_path.read_text(encoding="utf-8"))
        priv_saved = next(a for a in saved["accounts"] if a["username"] == "priv_u")
        self.assertTrue(priv_saved["enabled"])
        self.assertIsNone(priv_saved.get("last_error_category"))

        # Second 'e' on healthy enabled account disables it and deselects it
        state.selected_usernames.add("priv_u")
        self.assertTrue(state.handle_key("e"))
        self.assertFalse(state.current_entry()["enabled"])
        self.assertNotIn("priv_u", state.selected_usernames)

    def test_cycle_sort_mode_with_o_key_preserves_cursor_target(self):
        state = self._build_state()
        state.cursor_idx = 1  # natgeo (last_synced_at=None, archived_count=0)
        self.assertEqual(state.current_entry()["username"], "natgeo")
        self.assertEqual(state.sort_mode, "watchlist")

        # Cycle to 'oldest': never-synced accounts (natgeo, disabled_u, priv_u, gone_u) appear before nasa
        self.assertTrue(state.handle_key("o"))
        self.assertEqual(state.sort_mode, "oldest")
        self.assertEqual(state.current_entry()["username"], "natgeo")
        ordered_oldest = [e["username"] for e in state.entries]
        self.assertLess(ordered_oldest.index("natgeo"), ordered_oldest.index("nasa"))

        # Cycle to 'archived': nasa (archived_count=2) appears first, cursor still pinned on natgeo
        self.assertTrue(state.handle_key("o"))
        self.assertEqual(state.sort_mode, "archived")
        self.assertEqual(state.current_entry()["username"], "natgeo")
        self.assertEqual(state.entries[0]["username"], "nasa")

        # Cycle back to 'watchlist'
        self.assertTrue(state.handle_key("o"))
        self.assertEqual(state.sort_mode, "watchlist")
        self.assertEqual(state.entries[0]["username"], "nasa")
        self.assertEqual(state.current_entry()["username"], "natgeo")

    def test_extended_key_decoding_and_select_all_active_alias(self):
        self.assertEqual(ig_tui.IGTUIApp.decode_windows_ext_key("G"), "HOME")
        self.assertEqual(ig_tui.IGTUIApp.decode_windows_ext_key("O"), "END")
        self.assertEqual(ig_tui.IGTUIApp.decode_windows_ext_key("I"), "PGUP")
        self.assertEqual(ig_tui.IGTUIApp.decode_windows_ext_key("Q"), "PGDN")

        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[A"), "UP")
        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[B"), "DOWN")
        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[H"), "HOME")
        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[F"), "END")
        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[5~"), "PGUP")
        self.assertEqual(ig_tui.IGTUIApp.decode_ansi_sequence("\x1b[6~"), "PGDN")

        state = self._build_state()
        state.handle_key("END")
        self.assertEqual(state.cursor_idx, 4)
        state.handle_key("HOME")
        self.assertEqual(state.cursor_idx, 0)
        state.handle_key("PGDN")
        self.assertGreater(state.cursor_idx, 0)
        state.handle_key("PGUP")
        self.assertEqual(state.cursor_idx, 0)

        self.assertEqual(state.select_all_active(), 2)
        self.assertEqual(state.selected_usernames, {"nasa", "natgeo"})
        self.assertIs(ig_tui.IGTUIState.select_all_stale, ig_tui.IGTUIState.select_all_active)

    def test_parser_accepts_no_smart_update_and_abort_after(self):
        parser = ig_tui._build_parser()
        args = parser.parse_args(["--no-smart-update", "--abort-after", "3"])
        self.assertTrue(args.no_smart_update)
        self.assertEqual(args.abort_after, 3)

    def test_dirty_version_tracks_mutations_and_stays_constant_when_idle(self):
        state = self._build_state()
        v0 = state._version
        self.assertIsInstance(v0, int)

        # Pure reads must not bump _version
        _ = state.current_entry()
        _ = state.is_selected("nasa")
        self.assertEqual(state._version, v0)

        state.move_cursor(1)
        v1 = state._version
        self.assertGreater(v1, v0)

        state.toggle_select_current()
        v2 = state._version
        self.assertGreater(v2, v1)

        state.append_log("[OK] @natgeo -> +1 new, 0 skipped")
        v3 = state._version
        self.assertGreater(v3, v2)

        state.toggle_tab("3")
        v4 = state._version
        self.assertGreater(v4, v3)

        app = ig_tui.IGTUIApp(state=state)
        dirty1, key1 = app.check_dirty(None, 120, 40)
        self.assertTrue(dirty1)
        self.assertEqual(key1, (v4, 120, 40))

        dirty2, key2 = app.check_dirty(key1, 120, 40)
        self.assertFalse(dirty2)
        self.assertEqual(key2, key1)

        dirty3, key3 = app.check_dirty(key2, 100, 40)
        self.assertTrue(dirty3)
        self.assertEqual(key3, (v4, 100, 40))

    def test_dynamic_viewport_scales_with_height_and_updates_scroll_offset(self):
        state = self._build_state()
        state.entries = [
            {
                "username": f"user_{idx:02d}",
                "user_id": str(1000 + idx),
                "content_types": ["posts"],
                "enabled": True,
                "tags": [],
                "last_synced_at": None,
                "last_error_category": None,
                "last_error_at": None,
                "consecutive_failures": 0,
                "aliases": [],
                "archived_count": idx,
            }
            for idx in range(25)
        ]
        app = ig_tui.IGTUIApp(state=state)

        buf_tall = io.StringIO()
        con_tall = Console(file=buf_tall, record=True, width=120, height=50, no_color=True)
        con_tall.print(app.build_layout(width=120, height=50))
        txt_tall = con_tall.export_text()

        buf_short = io.StringIO()
        con_short = Console(file=buf_short, record=True, width=120, height=24, no_color=True)
        con_short.print(app.build_layout(width=120, height=24))
        txt_short = con_short.export_text()

        tall_rows = sum(1 for i in range(25) if f"@user_{i:02d}" in txt_tall)
        short_rows = sum(1 for i in range(25) if f"@user_{i:02d}" in txt_short)
        self.assertGreater(tall_rows, short_rows)

        # Moving cursor to END scrolls viewport down so @user_24 is rendered
        state.handle_key("END")
        buf_end = io.StringIO()
        con_end = Console(file=buf_end, record=True, width=120, height=24, no_color=True)
        con_end.print(app.build_layout(width=120, height=24))
        txt_end = con_end.export_text()
        self.assertGreater(state.scroll_offset, 0)
        self.assertIn("@user_24", txt_end)
        self.assertNotIn("@user_00", txt_end)

        # HOME resets scroll_offset back to 0
        state.handle_key("HOME")
        buf_home = io.StringIO()
        con_home = Console(file=buf_home, record=True, width=120, height=24, no_color=True)
        con_home.print(app.build_layout(width=120, height=24))
        txt_home = con_home.export_text()
        self.assertEqual(state.scroll_offset, 0)
        self.assertIn("@user_00", txt_home)

    def test_live_filter_mode_narrows_watchlist_and_esc_restores(self):
        state = self._build_state()
        app = ig_tui.IGTUIApp(state=state)

        self.assertTrue(state.handle_key("/"))
        self.assertEqual(state.modal_mode, "filter")
        for ch in "daily":
            self.assertTrue(state.handle_key(ch))
        self.assertEqual(state.filter_query, "daily")

        buf = io.StringIO()
        con = Console(file=buf, record=True, width=120, height=36, no_color=True)
        con.print(app.build_layout(width=120, height=36))
        filtered_txt = con.export_text()
        self.assertIn("@priv_u", filtered_txt)
        self.assertIn("@gone_u", filtered_txt)
        self.assertNotIn("@nasa", filtered_txt)
        self.assertNotIn("@natgeo", filtered_txt)

        # Enter locks filter and returns to navigation mode
        self.assertTrue(state.handle_key("\r"))
        self.assertIsNone(state.modal_mode)
        self.assertEqual(state.filter_query, "daily")

        # Esc clears active filter and restores all accounts
        self.assertTrue(state.handle_key("\x1b"))
        self.assertEqual(state.filter_query, "")
        self.assertEqual(len(state.filtered_entries()), 5)

    def test_add_modal_normalizes_profile_url_and_flags_duplicates(self):
        self.assertEqual(ig_tui._normalize_handle_input("https://www.instagram.com/nasa/?hl=en"), "nasa")
        self.assertEqual(ig_tui._normalize_handle_input("@ESA"), "ESA")

        state = self._build_state()
        app = ig_tui.IGTUIApp(state=state)

        # Duplicate URL preview
        self.assertTrue(state.handle_key("+"))
        for ch in "https://instagram.com/nasa/":
            state.handle_key(ch)

        buf_dup = io.StringIO()
        con_dup = Console(file=buf_dup, record=True, width=120, height=36, no_color=True)
        con_dup.print(app.build_layout(width=120, height=36))
        txt_dup = con_dup.export_text()
        self.assertIn("Normalized: @nasa", txt_dup)
        self.assertIn("Already in watchlist", txt_dup)

        state.handle_key("\r")
        self.assertEqual(sum(1 for e in state.entries if e["username"] == "nasa"), 1)
        self.assertIn("nasa", state.selected_usernames)

        # New target URL preview and commit
        self.assertTrue(state.handle_key("+"))
        for ch in "https://www.instagram.com/spacex/?igsh=xyz":
            state.handle_key(ch)

        buf_new = io.StringIO()
        con_new = Console(file=buf_new, record=True, width=120, height=36, no_color=True)
        con_new.print(app.build_layout(width=120, height=36))
        txt_new = con_new.export_text()
        self.assertIn("Normalized: @spacex", txt_new)
        self.assertIn("New target", txt_new)

        state.handle_key("\r")
        self.assertTrue(any(e["username"] == "spacex" for e in state.entries))

    def test_borderless_header_footer_adaptive_glyphs_and_semantic_logs(self):
        ascii_glyphs = ig_tui._select_glyphs(no_color=True, encoding="ascii")
        self.assertEqual(ascii_glyphs["checked"], "[x]")
        self.assertEqual(ascii_glyphs["pointer"], ">")

        utf_glyphs = ig_tui._select_glyphs(no_color=False, encoding="utf-8")
        self.assertEqual(utf_glyphs["checked"], "◉")
        self.assertEqual(utf_glyphs["pointer"], "▸")
        self.assertEqual(utf_glyphs["brand"], "◈")

        state = self._build_state()
        state.append_log("[OK] @nasa -> +3 new, 1 skipped")
        state.append_log("[DRY] @natgeo -> +0 new, 0 skipped")
        state.append_log("[Batch] Waiting 15.0s inter-account jitter...")
        state.append_log("[RATE_LIMITED] HTTP 429 on @nasa")

        app = ig_tui.IGTUIApp(state=state)
        layout = app.build_layout(width=120, height=36, no_color=False)
        self.assertEqual(layout["header"].size, 3)
        self.assertEqual(layout["footer"].size, 1)

        monitor_panel = app.render_monitor(max_log_lines=6)
        spans = monitor_panel.renderable.spans
        span_styles = [str(s.style) for s in spans]
        self.assertTrue(any(ig_tui.THEME["green"] in st for st in span_styles))
        self.assertTrue(any(ig_tui.THEME["yellow"] in st for st in span_styles))
        self.assertTrue(any(ig_tui.THEME["blue"] in st for st in span_styles))
        self.assertTrue(any(ig_tui.THEME["red"] in st and "bold" in st for st in span_styles))

    def test_safety_anonymous_session_matches_powershell_and_isolates_authenticated_sessions(self):
        from datetime import datetime, timezone

        today_utc = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "anonymous": {
                                "Status": "VelocityLimit",
                                "Reason": "HTTP 429 from Safety.ps1",
                                "BlockedUntil": "2099-01-01T00:00:00+00:00",
                                "StrikeHistory": [],
                                "DailyQuota": {"Date": today_utc, "Downloaded": 12, "Limit": 500},
                            },
                            "default": {
                                "Status": "SoftBan",
                                "Reason": "Default ban",
                                "BlockedUntil": "2099-01-01T00:00:00+00:00",
                                "StrikeHistory": [],
                                "DailyQuota": {"Date": today_utc, "Downloaded": 0, "Limit": 500},
                            },
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state = self._build_state()
        state.selected_usernames = {"nasa"}
        calls = []

        class _ShouldNotRunEngine:
            def download_account(self, **kwargs):
                calls.append(kwargs)
                raise AssertionError("Engine must not run when anonymous session is blocked")

        summary = state.run_batch_sync(engine_factory=lambda: _ShouldNotRunEngine())
        self.assertEqual(calls, [])
        self.assertEqual(summary["processed"], 0)
        self.assertTrue(any("[SAFETY_BLOCKED]" in line for line in state.log_lines))

        uid_summary = ig_tui._read_safety_summary(self.safety_path, "uid:222222222")
        self.assertFalse(uid_summary["is_blocked"])
        self.assertEqual(uid_summary["status"], "Clean")

        self.safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "anonymous": {
                                "Status": "Clean",
                                "BlockedUntil": None,
                                "StrikeHistory": [],
                                "DailyQuota": {"Date": today_utc, "Downloaded": 12, "Limit": 500},
                            }
                        }
                    },
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        state2 = self._build_state()
        state2.selected_usernames = {"nasa"}

        class _OkEngine:
            def download_account(self, **_kwargs):
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="OK",
                    downloaded=3,
                    skipped=0,
                    simulated=0,
                    user_id="528817151",
                )

        state2.run_batch_sync(engine_factory=lambda: _OkEngine(), jitter_fn=lambda: 0.0)
        saved = json.loads(self.safety_path.read_text(encoding="utf-8"))
        self.assertEqual(saved["Instagram"]["Sessions"]["anonymous"]["DailyQuota"]["Downloaded"], 15)
        self.assertNotIn("default", saved["Instagram"]["Sessions"])

    def test_dirty_version_bumps_before_download_starts_and_on_worker_start(self):
        state = self._build_state()
        state.selected_usernames = {"nasa"}
        v_before = state._version
        observed = {}

        class _InspectEngine:
            def download_account(self, **_kwargs):
                observed["version"] = state._version
                observed["target"] = state.current_target
                observed["running"] = state.is_running
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="OK",
                    downloaded=1,
                    skipped=0,
                    simulated=0,
                    user_id="528817151",
                )

        state.run_batch_sync(engine_factory=lambda: _InspectEngine(), jitter_fn=lambda: 0.0)
        self.assertGreater(observed["version"], v_before)
        self.assertEqual(observed["target"], "nasa")
        self.assertTrue(observed["running"])

        app = ig_tui.IGTUIApp(state=state)
        v_worker_before = state._version
        with mock.patch("threading.Thread") as mock_thread:
            app._start_worker(dry_run=True)
            self.assertGreater(state._version, v_worker_before)
            mock_thread.return_value.start.assert_called_once()
        state.is_running = False

    def test_filtered_cursor_rips_focused_filtered_target_not_first_entry(self):
        state = self._build_state()
        state.handle_key("/")
        for ch in "gone_u":
            state.handle_key(ch)
        state.handle_key("\r")
        self.assertEqual(state.selected_usernames, set())
        self.assertEqual(state.current_entry()["username"], "gone_u")

        calls = []

        class _CaptureEngine:
            def download_account(self, target, **_kwargs):
                calls.append(target)
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="OK",
                    downloaded=0,
                    skipped=1,
                    simulated=0,
                    user_id=None,
                )

        state.run_batch_sync(engine_factory=lambda: _CaptureEngine(), jitter_fn=lambda: 0.0)
        self.assertEqual(calls, ["gone_u"])

    def test_post_sync_archive_count_uses_user_id_and_dry_run_logs_dry_tag(self):
        conn = sqlite3.connect(str(self.archive_path))
        try:
            conn.execute("INSERT INTO archive VALUES ('instagram_787132_1')")
            conn.commit()
        finally:
            conn.close()

        state = self._build_state()
        state.selected_usernames = {"natgeo"}

        class _OkEngine:
            def download_account(self, **_kwargs):
                return SimpleNamespace(
                    success=True,
                    exit_code=0,
                    error_category="OK",
                    downloaded=1,
                    skipped=0,
                    simulated=0,
                    user_id=None,
                )

        state.run_batch_sync(engine_factory=lambda: _OkEngine(), jitter_fn=lambda: 0.0)
        natgeo_entry = next(e for e in state.entries if e["username"] == "natgeo")
        self.assertEqual(natgeo_entry["archived_count"], 1)

        state.dry_run = True
        state.selected_usernames = {"nasa"}
        state.run_batch_sync(engine_factory=lambda: _OkEngine(), jitter_fn=lambda: 0.0)
        self.assertTrue(any("[DRY] @nasa" in line for line in state.log_lines))

    def test_watchlist_table_box_none_resting_borders_and_ascii_header_footer(self):
        state = self._build_state()
        app = ig_tui.IGTUIApp(state=state)

        watchlist_panel = app.render_watchlist()
        inspector_panel = app.render_inspector()
        monitor_panel = app.render_monitor()

        self.assertIsNone(watchlist_panel.renderable.box)
        self.assertEqual(watchlist_panel.border_style, ig_tui.THEME["surface0"])
        self.assertEqual(inspector_panel.border_style, ig_tui.THEME["surface0"])
        self.assertEqual(monitor_panel.border_style, ig_tui.THEME["surface0"])

        hdr_ascii = app.render_header(width=120, glyphs=ig_tui.ASCII_GLYPHS)
        ftr_ascii = app.render_footer(width=120, glyphs=ig_tui.ASCII_GLYPHS)
        self.assertTrue(hdr_ascii.plain.isascii())
        self.assertTrue(ftr_ascii.plain.isascii())


if __name__ == "__main__":
    unittest.main(verbosity=2)
