#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for EmptyX.Downloader Instagram engine and CLI IPC (Milestone M1).
"""

import atexit
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

# Ensure UTF-8 console output without failing on Windows codepages
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

# Isolate APPDATA before importing core.config / core.history so live %APPDATA% is untouched
_TEST_APPDATA = tempfile.TemporaryDirectory(prefix="emptyx_ig_test_")
atexit.register(_TEST_APPDATA.cleanup)
os.environ["APPDATA"] = _TEST_APPDATA.name

# Prepend Private/Resources/Python to sys.path (matching Tests/test_missav_unpack.py)
PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

import main as ig_main  # noqa: E402
from core.engines import instagram as ig_mod  # noqa: E402
from core.engines.instagram import (  # noqa: E402
    AccountResult,
    InstagramEngine,
    ParsedTarget,
    RunSummary,
    classify_error,
    parse_target,
    scrub_secrets,
)


class _DummyProcess:
    def __init__(self, lines, returncode=0):
        self.stdout = io.StringIO("".join(f"{line}\n" for line in lines))
        self.returncode = returncode

    def wait(self):
        return self.returncode


class _MemoryHistory:
    def __init__(self):
        self.records = []

    def add(self, item):
        self.records.append(dict(item))


class _DictConfig:
    def __init__(self, data=None):
        self.data = dict(data or {})

    def get(self, key, default=None):
        return self.data.get(key, default)


class TestParseTarget(unittest.TestCase):
    def test_plain_and_at_handle(self):
        res1 = parse_target("nasa")
        self.assertEqual(res1, ParsedTarget("profile", "https://www.instagram.com/nasa/", "nasa", "nasa"))

        res2 = parse_target("  @nat.geo_1  ")
        self.assertEqual(res2, ParsedTarget("profile", "https://www.instagram.com/nat.geo_1/", "nat.geo_1", "nat.geo_1"))

    def test_profile_url_strips_query_and_fragment_and_tab_routes(self):
        for url in [
            "https://www.instagram.com/nasa/?igsh=MzRlODBiNWFlZA==#top",
            "https://instagram.com/nasa/posts/?hl=en",
            "https://www.instagram.com/nasa/reels/#grid",
            "https://www.instagram.com/nasa/highlights/",
            "https://www.instagram.com/nasa/tagged/",
            "https://www.instagram.com/stories/nasa/?utm_source=ig",
            "instagram.com/nasa/",
        ]:
            res = parse_target(url)
            self.assertEqual(res.kind, "profile", msg=url)
            self.assertEqual(res.target_url, "https://www.instagram.com/nasa/", msg=url)
            self.assertEqual(res.history_id, "nasa", msg=url)
            self.assertEqual(res.username, "nasa", msg=url)

    def test_direct_media_and_collection_urls_passthrough(self):
        cases = [
            ("https://www.instagram.com/p/C123abc/?igsh=foo#bar", "https://www.instagram.com/p/C123abc/", "post:C123abc", None),
            ("https://www.instagram.com/reel/R456def/?hl=en", "https://www.instagram.com/reel/R456def/", "reel:R456def", None),
            ("https://www.instagram.com/reels/R789ghi/", "https://www.instagram.com/reels/R789ghi/", "reel:R789ghi", None),
            ("https://www.instagram.com/tv/TV123xyz/", "https://www.instagram.com/tv/TV123xyz/", "tv:TV123xyz", None),
            ("https://www.instagram.com/nasa/p/P999/", "https://www.instagram.com/nasa/p/P999/", "post:P999", "nasa"),
            ("https://www.instagram.com/nasa/reel/R999/", "https://www.instagram.com/nasa/reel/R999/", "reel:R999", "nasa"),
            ("https://www.instagram.com/share/p/SH123/?igsh=1", "https://www.instagram.com/share/p/SH123/", "share:SH123", None),
            ("https://www.instagram.com/share/SH456/", "https://www.instagram.com/share/SH456/", "share:SH456", None),
            ("https://www.instagram.com/stories/highlights/17987654321/", "https://www.instagram.com/stories/highlights/17987654321/", "highlight:17987654321", None),
            ("https://www.instagram.com/stories/nasa/3344556677/?igsh=1", "https://www.instagram.com/stories/nasa/3344556677/", "story:nasa:3344556677", "nasa"),
        ]
        for raw, exp_url, exp_hid, exp_user in cases:
            res = parse_target(raw)
            self.assertEqual(res.kind, "media", msg=raw)
            self.assertEqual(res.target_url, exp_url, msg=raw)
            self.assertEqual(res.history_id, exp_hid, msg=raw)
            self.assertEqual(res.username, exp_user, msg=raw)

    def test_invalid_targets_raise_value_error(self):
        invalid = [
            "",
            "   ",
            ".",
            "..",
            "@..",
            "bad user!",
            "a" * 31,
            "https://example.com/nasa/",
            "https://www.instagram.com/",
            "https://www.instagram.com/explore/",
            "https://www.instagram.com/p/",
            "https://www.instagram.com/accounts/login/",
            "https://www.instagram.com/stories/highlights/",
        ]
        for raw in invalid:
            with self.assertRaises(ValueError, msg=raw):
                parse_target(raw)

    def test_parse_username_backward_compat_wrapper(self):
        engine = InstagramEngine()
        self.assertEqual(engine.parse_username("https://www.instagram.com/nasa/?igsh=1"), "nasa")
        self.assertEqual(engine.parse_username("https://www.instagram.com/explore/"), "")


class TestIncludeAndAuth(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.history = _MemoryHistory()
        self.cfg = _DictConfig({"InstagramPath": os.path.join(self.tmp.name, "out")})
        self.engine = InstagramEngine()

        p_hist = mock.patch.object(ig_mod, "history", self.history)
        p_cfg = mock.patch.object(ig_mod, "config", self.cfg)
        p_env = mock.patch.dict(os.environ, {"APPDATA": self.tmp.name})
        p_hist.start()
        p_cfg.start()
        p_env.start()
        self.addCleanup(p_hist.stop)
        self.addCleanup(p_cfg.stop)
        self.addCleanup(p_env.stop)

    def test_single_process_profile_include_and_tagged_with_all(self):
        cookie_path = Path(self.tmp.name) / "cookies.txt"
        cookie_path.write_text("# Netscape HTTP Cookie File\n", encoding="utf-8")

        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/a.jpg"], 0)) as m_popen:
            res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                content_types=["all", "tagged"],
                cookies_file=str(cookie_path),
            )
        self.assertTrue(res.success)
        self.assertEqual(m_popen.call_count, 1)
        cmd = m_popen.call_args[0][0]
        self.assertIn("-o", cmd)
        idx = cmd.index("-o")
        self.assertEqual(cmd[idx + 1], "extractor.instagram.include=posts,reels,stories,highlights,tagged")
        self.assertEqual(cmd[-1], "https://www.instagram.com/nasa/")

    def test_anonymous_all_narrows_to_posts_reels_with_warning(self):
        buf = io.StringIO()
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/a.jpg"], 0)) as m_popen, \
             mock.patch("sys.stdout", buf):
            res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                content_types=["all"],
                anonymous=True,
            )
        self.assertTrue(res.success)
        cmd = m_popen.call_args[0][0]
        idx = cmd.index("-o")
        self.assertEqual(cmd[idx + 1], "extractor.instagram.include=posts,reels")
        out = buf.getvalue()
        self.assertIn("Running in Anonymous Mode", out)
        self.assertIn("posts,reels", out)

    def test_anonymous_explicit_stories_or_highlights_fails_fast_zero_subprocesses(self):
        for ctype in (["stories"], ["highlights"], ["all", "stories"]):
            with mock.patch("subprocess.Popen") as m_popen:
                res = self.engine.download_account(
                    target="nasa",
                    output_dir=os.path.join(self.tmp.name, "dl"),
                    content_types=ctype,
                    anonymous=True,
                )
            self.assertFalse(res.success)
            self.assertEqual(res.exit_code, 2)
            self.assertEqual(res.error_category, "AUTH_REQUIRED")
            self.assertEqual(m_popen.call_count, 0)

    def test_media_passthrough_omits_include_override(self):
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/post.mp4"], 0)) as m_popen:
            res = self.engine.download_account(
                target="https://www.instagram.com/reel/R123/?igsh=abc",
                output_dir=os.path.join(self.tmp.name, "dl"),
                content_types=["all"],
                anonymous=True,
            )
        self.assertTrue(res.success)
        cmd = m_popen.call_args[0][0]
        self.assertFalse(any("extractor.instagram.include" in arg for arg in cmd))
        self.assertEqual(cmd[-1], "https://www.instagram.com/reel/R123/")
        self.assertEqual(res.history_id, "reel:R123")

    def test_missing_explicit_cookies_fails_fast_without_fallback(self):
        self.cfg.data["InstagramBrowser"] = "chrome"
        missing_path = os.path.join(self.tmp.name, "does_not_exist.txt")
        with mock.patch("subprocess.Popen") as m_popen:
            res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                cookies_file=missing_path,
            )
        self.assertFalse(res.success)
        self.assertEqual(res.exit_code, 2)
        self.assertEqual(res.error_category, "COOKIE_ACCESS_ERROR")
        self.assertEqual(m_popen.call_count, 0)

    def test_browser_cookies_overrides_config_cookie_and_anonymous_blocks_config(self):
        cfg_cookie = Path(self.tmp.name) / "cfg_cookies.txt"
        cfg_cookie.write_text("# Netscape HTTP Cookie File\n", encoding="utf-8")
        self.cfg.data["InstagramCookiePath"] = str(cfg_cookie)
        self.cfg.data["InstagramBrowser"] = "firefox"

        with mock.patch("subprocess.Popen", return_value=_DummyProcess([], 0)) as m_popen:
            self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                browser_cookies="chrome:Profile 1",
            )
        cmd = m_popen.call_args[0][0]
        self.assertIn("--cookies-from-browser", cmd)
        self.assertEqual(cmd[cmd.index("--cookies-from-browser") + 1], "chrome:Profile 1")
        self.assertNotIn("--cookies", cmd)

        with mock.patch("subprocess.Popen", return_value=_DummyProcess([], 0)) as m_popen2:
            self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
            )
        cmd2 = m_popen2.call_args[0][0]
        self.assertNotIn("--cookies", cmd2)
        self.assertNotIn("--cookies-from-browser", cmd2)

        # Missing config InstagramCookiePath falls back to config InstagramBrowser
        self.cfg.data["InstagramCookiePath"] = os.path.join(self.tmp.name, "missing_cfg_cookie.txt")
        with mock.patch("subprocess.Popen", return_value=_DummyProcess([], 0)) as m_popen3:
            self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
            )
        cmd3 = m_popen3.call_args[0][0]
        self.assertIn("--cookies-from-browser", cmd3)
        self.assertEqual(cmd3[cmd3.index("--cookies-from-browser") + 1], "firefox")


class TestCliAndDryRun(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.history = _MemoryHistory()
        self.cfg = _DictConfig({"InstagramPath": os.path.join(self.tmp.name, "out")})
        self.engine = InstagramEngine()

        for p in (
            mock.patch.object(ig_mod, "history", self.history),
            mock.patch.object(ig_mod, "config", self.cfg),
            mock.patch.dict(os.environ, {"APPDATA": self.tmp.name}),
        ):
            p.start()
            self.addCleanup(p.stop)

    def test_smart_update_abort_after_max_items_verbose_and_emergency_overrides_fast(self):
        with mock.patch("subprocess.Popen", return_value=_DummyProcess([], 0)) as m_popen:
            self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                smart_update=True,
                abort_after=5,
                max_items=12,
                verbose=True,
                fast_mode=True,
                emergency_mode=True,
                anonymous=True,
            )
        cmd = m_popen.call_args[0][0]
        self.assertIn("--abort", cmd)
        self.assertEqual(cmd[cmd.index("--abort") + 1], "5")
        self.assertIn("--range", cmd)
        self.assertEqual(cmd[cmd.index("--range") + 1], "1-12")
        self.assertIn("--write-log", cmd)
        self.assertIn("--sleep-request", cmd)
        self.assertEqual(cmd[cmd.index("--sleep-request") + 1], "8-15")
        self.assertEqual(cmd[cmd.index("--sleep") + 1], "10-20")
        self.assertNotIn("0.5", cmd)

    def test_dry_run_skips_archive_dirs_and_history_and_counts_simulated(self):
        out_dir = Path(self.tmp.name) / "nonexistent_out"
        archive_file = Path(self.tmp.name) / "nonexistent_arch" / "arch.sqlite"
        sim_lines = [
            "# E:\\IDM\\IG\\nasa\\01.jpg",
            "# E:\\IDM\\IG\\nasa\\02.mp4",
            "# E:\\IDM\\IG\\nasa\\02.mp4.json",
        ]
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(sim_lines, 0)) as m_popen:
            res = self.engine.download_account(
                target="nasa",
                output_dir=str(out_dir),
                archive_file=str(archive_file),
                dry_run=True,
                anonymous=True,
            )
        cmd = m_popen.call_args[0][0]
        self.assertIn("--simulate", cmd)
        self.assertNotIn("--download-archive", cmd)
        self.assertFalse(out_dir.exists())
        self.assertFalse(archive_file.parent.exists())
        self.assertEqual(self.history.records, [])
        self.assertEqual(res.simulated, 2)
        self.assertEqual(res.downloaded, 0)
        self.assertEqual(res.skipped, 0)

    def test_main_strict_parse_args_unknown_flag_exits_1_and_writes_json(self):
        json_path = Path(self.tmp.name) / "summary.json"
        with self.assertRaises(SystemExit) as cm:
            ig_main.main(["nasa", "--unknown-flag", "--json-file", str(json_path)])
        self.assertEqual(cm.exception.code, 1)
        data = json.loads(json_path.read_text(encoding="utf-8"))
        self.assertEqual(data["exit_code"], 1)
        self.assertEqual(data["error_category"], "INPUT_ERROR")


class TestSubprocessClassifierAndLogs(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.history = _MemoryHistory()
        self.cfg = _DictConfig({"InstagramPath": os.path.join(self.tmp.name, "out")})
        self.engine = InstagramEngine()

        for p in (
            mock.patch.object(ig_mod, "history", self.history),
            mock.patch.object(ig_mod, "config", self.cfg),
            mock.patch.dict(os.environ, {"APPDATA": self.tmp.name}),
        ):
            p.start()
            self.addCleanup(p.stop)

    def test_utf8_popen_args_and_stdout_counting_excludes_json(self):
        lines = [
            "E:\\IG\\nasa\\photo_café_🎉.jpg",
            "E:\\IG\\nasa\\photo_café_🎉.jpg.json",
            "# E:\\IG\\nasa\\old_video.mp4",
        ]
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(lines, 0)) as m_popen:
            res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
            )
        kwargs = m_popen.call_args[1]
        self.assertEqual(kwargs["encoding"], "utf-8")
        self.assertEqual(kwargs["errors"], "replace")
        self.assertEqual(kwargs["env"]["PYTHONUTF8"], "1")
        self.assertEqual(kwargs["env"]["PYTHONIOENCODING"], "utf-8")
        self.assertEqual(res.downloaded, 1)
        self.assertEqual(res.skipped, 1)

    def test_classifier_precedence_and_cookie_error_on_rc_zero(self):
        # COOKIE_ACCESS_ERROR detected even on rc == 0 with 0 downloaded
        cat, code = classify_error(0, "[warning] cookies: Failed to load (DPAPI error)", True, True, 0)
        self.assertEqual((cat, code), ("COOKIE_ACCESS_ERROR", 2))

        # COOKIE_ACCESS_ERROR beats AUTH_REQUIRED (16)
        cat, code = classify_error(16, "Invalid Netscape cookies.txt\nlogin required", True, True, 0)
        self.assertEqual((cat, code), ("COOKIE_ACCESS_ERROR", 2))

        # RATE_LIMITED (8) beats AUTH_REQUIRED (16)
        cat, code = classify_error(24, "429 Please wait a few minutes\nlogin required", True, True, 0)
        self.assertEqual((cat, code), ("RATE_LIMITED", 3))

        # 2+ HTTP redirect to home page with rc != 0 -> RATE_LIMITED
        cat, code = classify_error(4, "HTTP redirect to home page\nHTTP redirect to home page", True, True, 0)
        self.assertEqual((cat, code), ("RATE_LIMITED", 3))

        # Unauthenticated topsearch 404 -> AUTH_REQUIRED
        cat, code = classify_error(4, "topsearch 404 NotFoundError", False, False, 0)
        self.assertEqual((cat, code), ("AUTH_REQUIRED", 2))

        # Private account (rc=4) -> PRIVATE_ACCOUNT
        cat, code = classify_error(4, "User's posts are private", True, True, 0)
        self.assertEqual((cat, code), ("PRIVATE_ACCOUNT", 2))

        # 404 NotFound (rc=4) -> NOT_FOUND
        cat, code = classify_error(4, "HttpError: 404 Not Found", True, True, 0)
        self.assertEqual((cat, code), ("NOT_FOUND", 1))

        # InputError (rc=32) -> INPUT_ERROR
        cat, code = classify_error(32, "InputError: bad input", True, True, 0)
        self.assertEqual((cat, code), ("INPUT_ERROR", 1))

        # Generic non-zero -> EXECUTION_ERROR
        cat, code = classify_error(1, "Unexpected failure", True, True, 0)
        self.assertEqual((cat, code), ("EXECUTION_ERROR", 1))

        # Clean -> OK
        cat, code = classify_error(0, "ok", False, False, 3)
        self.assertEqual((cat, code), ("OK", 0))

    def test_scrubbed_daily_rotating_log_hint_and_retention(self):
        raw_secret = (
            "Cookie: sessionid=secret123; csrftoken=csrf456\n"
            "Authorization: Bearer abc.def.ghi\n"
            ".instagram.com\tTRUE\t/\tTRUE\t0\tsessionid\traw_cookie_val\n"
        )
        scrubbed = scrub_secrets(raw_secret)
        self.assertNotIn("secret123", scrubbed)
        self.assertNotIn("csrf456", scrubbed)
        self.assertNotIn("abc.def.ghi", scrubbed)
        self.assertNotIn("raw_cookie_val", scrubbed)
        self.assertIn("[REDACTED]", scrubbed)

        logs_dir = Path(self.tmp.name) / "EmptyX" / "Downloader" / "logs"
        logs_dir.mkdir(parents=True, exist_ok=True)
        stale_log = logs_dir / "ig-20200101.log"
        stale_log.write_text("old log\n", encoding="utf-8")
        from datetime import datetime, timedelta
        recent_day = (datetime.now() - timedelta(days=5)).strftime("%Y%m%d")
        recent_log = logs_dir / f"ig-{recent_day}.log"
        recent_log.write_text("recent log\n", encoding="utf-8")
        today_log = logs_dir / f"ig-{datetime.now().strftime('%Y%m%d')}.log"

        # Clean run (exit_code == 0) must not write daily error log
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/a.jpg"], 0)):
            ok_res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
            )
        self.assertEqual(ok_res.exit_code, 0)
        self.assertFalse(today_log.exists())

        buf = io.StringIO()
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["sessionid=supersecret", "HttpError: 429"], 8)), \
             mock.patch("sys.stdout", buf):
            res = self.engine.download_account(
                target="nasa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
            )
        self.assertEqual(res.exit_code, 3)
        self.assertTrue(today_log.exists())
        self.assertFalse(stale_log.exists())
        self.assertTrue(recent_log.exists())

        text = today_log.read_text(encoding="utf-8")
        self.assertNotIn("supersecret", text)
        self.assertIn("[REDACTED]", text)
        hint_lines = [line for line in buf.getvalue().splitlines() if str(today_log) in line]
        self.assertEqual(len(hint_lines), 1)

        # Second error on same day appends instead of overwriting
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(["404 Not Found"], 4)):
            self.engine.download_account(
                target="esa",
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
            )
        appended = today_log.read_text(encoding="utf-8")
        self.assertIn("Target=nasa", appended)
        self.assertIn("Target=esa", appended)

    def test_gallery_dl_conf_and_requirements_hygiene(self):
        conf_path = PYTHON_ROOT / "gallery-dl.conf"
        conf = json.loads(conf_path.read_text(encoding="utf-8"))
        ig_conf = conf["extractor"]["instagram"]
        self.assertNotIn("user-agent", ig_conf)
        self.assertNotIn("user-strategy", ig_conf)
        headers = ig_conf.get("headers", {})
        self.assertNotIn("Accept-Encoding", headers)
        self.assertIn("sleep", ig_conf)
        self.assertIn("sleep-request", ig_conf)
        self.assertIn("sleep-429", ig_conf)
        self.assertIn("directory", ig_conf)
        self.assertIn("filename", ig_conf)
        self.assertIn("downloader", conf)

        req_lines = [
            line.strip()
            for line in (PYTHON_ROOT / "requirements.txt").read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
        self.assertIn("gallery-dl>=1.32.0", req_lines)
        self.assertIn("instaloader>=4.14", req_lines)


class TestBatchAndJsonIpc(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.history = _MemoryHistory()
        self.cfg = _DictConfig({"InstagramPath": os.path.join(self.tmp.name, "out")})
        self.engine = InstagramEngine()

        for p in (
            mock.patch.object(ig_mod, "history", self.history),
            mock.patch.object(ig_mod, "config", self.cfg),
            mock.patch.dict(os.environ, {"APPDATA": self.tmp.name}),
        ):
            p.start()
            self.addCleanup(p.stop)

    def test_batch_short_circuits_on_exit_2_and_3_and_continues_on_1(self):
        # Exit 2 short-circuit
        with mock.patch("subprocess.Popen", side_effect=[
            _DummyProcess(["/out/a.jpg"], 0),
            _DummyProcess(["login required"], 16),
            _DummyProcess(["/out/c.jpg"], 0),
        ]) as m_popen, mock.patch("time.sleep") as m_sleep:
            summary = self.engine.download_batch(
                targets=["acct1", "acct2", "acct3"],
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
                account_delay=3.0,
            )
        self.assertEqual(m_popen.call_count, 2)
        self.assertEqual(summary.exit_code, 2)
        self.assertEqual(summary.error_category, "AUTH_REQUIRED")
        self.assertEqual(len(summary.accounts), 2)
        self.assertEqual(m_sleep.call_count, 1)

        # Exit 1 continues, exit 3 aggregates over 1 (3 > 2 > 1 > 0) and emergency_mode sets >= 15s delay
        with mock.patch("subprocess.Popen", side_effect=[
            _DummyProcess(["404 Not Found"], 4),
            _DummyProcess(["429 Too Many Requests"], 8),
            _DummyProcess(["/out/c.jpg"], 0),
        ]) as m_popen2, mock.patch("time.sleep") as m_sleep2:
            summary2 = self.engine.download_batch(
                targets=["missing_user", "ratelimited_user", "never_reached"],
                output_dir=os.path.join(self.tmp.name, "dl"),
                anonymous=True,
                account_delay=3.0,
                emergency_mode=True,
            )
        self.assertEqual(m_popen2.call_count, 2)
        self.assertEqual(summary2.exit_code, 3)
        self.assertEqual(summary2.error_category, "RATE_LIMITED")
        m_sleep2.assert_called_once_with(15.0)

    def test_history_record_and_main_json_ipc_and_all_tagged(self):
        json_path = Path(self.tmp.name) / "run.json"
        with mock.patch.object(ig_mod, "instagram_engine", self.engine), \
             mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/a.jpg"], 0)) as m_popen:
            with self.assertRaises(SystemExit) as cm:
                ig_main.main([
                    "nasa",
                    "--all",
                    "--tagged",
                    "--anonymous",
                    "--output", os.path.join(self.tmp.name, "dl"),
                    "--json-file", str(json_path),
                ])
        self.assertEqual(cm.exception.code, 0)
        cmd = m_popen.call_args[0][0]
        self.assertEqual(cmd[cmd.index("-o") + 1], "extractor.instagram.include=posts,reels,tagged")

        payload = json.loads(json_path.read_text(encoding="utf-8"))
        self.assertEqual(payload["exit_code"], 0)
        self.assertEqual(payload["error_category"], "OK")
        self.assertEqual(payload["totals"]["downloaded"], 1)
        self.assertEqual(len(payload["accounts"]), 1)

        self.assertEqual(len(self.history.records), 1)
        rec = self.history.records[0]
        self.assertEqual(rec["VideoId"], "nasa")
        self.assertEqual(rec["Account"], "nasa")
        self.assertEqual(rec["Platform"], "Instagram")
        self.assertTrue(rec["Success"])
        self.assertIsNone(rec["ErrorCategory"])
        self.assertEqual(rec["ContentTypes"], ["posts", "reels", "tagged"])

    def test_main_early_validation_failures_emit_json(self):
        for bad_argv in [
            ["--batch-file", os.path.join(self.tmp.name, "missing.txt")],
            ["nasa", "--abort-after", "-1"],
            ["nasa", "--max-items", "0"],
            [],
        ]:
            json_path = Path(self.tmp.name) / f"err_{len(bad_argv)}.json"
            with self.assertRaises(SystemExit) as cm:
                ig_main.main(bad_argv + ["--json-file", str(json_path)])
            self.assertEqual(cm.exception.code, 1)
            data = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertEqual(data["exit_code"], 1)
            self.assertEqual(data["error_category"], "INPUT_ERROR")

    def test_captures_user_id_detects_rename_without_stray_metadata_files(self):
        from core.accounts import AccountStore

        accounts_path = Path(self.tmp.name) / "EmptyX" / "Downloader" / "accounts.json"
        store = AccountStore(path=accounts_path)
        store.record_identity("555888", "old_creator", seen_at="2026-11-20T00:00:00Z")

        dl_dir = Path(self.tmp.name) / "dl_rename"
        lines = [
            "[EMPTYX_META] user_id=555888 username=new_creator",
            str(dl_dir / "new_creator" / "posts" / "2026-11-27_abc_1.jpg"),
        ]
        buf = io.StringIO()
        with mock.patch("subprocess.Popen", return_value=_DummyProcess(lines, 0)) as m_popen, \
             mock.patch("sys.stdout", buf):
            res = self.engine.download_account(
                target="new_creator",
                output_dir=str(dl_dir),
                anonymous=True,
                metadata=False,
            )
        cmd = m_popen.call_args[0][0]
        self.assertNotIn("--write-metadata", cmd)
        self.assertTrue(res.success)
        self.assertEqual(res.downloaded, 1)
        self.assertEqual(res.user_id, "555888")
        out = buf.getvalue()
        self.assertNotIn("[EMPTYX_META]", out)
        self.assertIn("old_creator", out)
        self.assertIn("new_creator", out)

        reloaded = AccountStore(path=accounts_path).get("555888")
        self.assertIsNotNone(reloaded)
        self.assertEqual(reloaded.current_username, "new_creator")
        self.assertIn("old_creator", reloaded.aliases)

    def test_main_no_color_flag_emits_zero_ansi_and_valid_json_ipc(self):
        import re as _re
        json_path = Path(self.tmp.name) / "nocolor_run.json"
        buf = io.StringIO()
        with mock.patch.object(ig_mod, "instagram_engine", self.engine), \
             mock.patch("subprocess.Popen", return_value=_DummyProcess(["/out/a.jpg"], 0)), \
             mock.patch("sys.stdout", buf):
            with self.assertRaises(SystemExit) as cm:
                ig_main.main([
                    "nasa",
                    "--anonymous",
                    "--no-color",
                    "--output", os.path.join(self.tmp.name, "dl"),
                    "--json-file", str(json_path),
                ])
        self.assertEqual(cm.exception.code, 0)
        self.assertIsNone(_re.search(r"\x1b\[[0-9;]*[A-Za-z]", buf.getvalue()))
        payload = json.loads(json_path.read_text(encoding="utf-8"))
        self.assertEqual(payload["exit_code"], 0)
        self.assertEqual(payload["totals"]["downloaded"], 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
