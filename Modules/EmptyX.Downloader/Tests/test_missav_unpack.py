#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
test_missav_unpack.py :: Unit tests for MissAV engine and TUI components
"""

import asyncio
import os
import re
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock, patch

from aiohttp.test_utils import TestClient, TestServer

# Ensure UTF-8 output encoding
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

# Add JAV engine directory to sys.path
ENGINE_DIR = Path(__file__).resolve().parent.parent / "Private" / "Engines" / "JAV"
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))

import missav_engine  # noqa: E402
import missav_tui  # noqa: E402
from missav_engine import (  # noqa: E402
    HLSLoopbackProxy,
    extract_packed_js,
    fetch_missav_data,
    normalize_missav_url,
    unpack_dean_edwards,
)


class _FakeStreamReader:
    def __init__(self, chunks):
        self._chunks = list(chunks)

    async def read(self, _n=-1):
        if self._chunks:
            return self._chunks.pop(0)
        return b""


class TestMissAVEngine(unittest.TestCase):
    def test_normalize_missav_url(self):
        url, code = normalize_missav_url("SSIS-123")
        self.assertTrue("ssis-123" in url and ("missav.ws" in url or "missav.com" in url))
        self.assertEqual(code, "SSIS-123")

        url2, code2 = normalize_missav_url("https://missav.com/en/fc2-ppv-1234567")
        self.assertEqual(code2, "FC2-PPV-1234567")

        url3, code3 = normalize_missav_url("https://missav.ai/dm13/ipx-534")
        self.assertEqual(code3, "IPX-534")

    def test_unpack_dean_edwards(self):
        p = '0 1="2";'
        a = 3
        c = 3
        k = ["var", "source", "https"]
        unpacked = unpack_dean_edwards(p, a, c, k)
        self.assertEqual(unpacked, 'var source="https";')

    def test_extract_packed_js(self):
        html_sample = """
        <html>
        <head><title>Test</title></head>
        <body>
        <script>
        eval(function(p,a,c,k,e,d){return p}('0 1="https://surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8";',3,3,'const|source|test'.split('|'),0,{}))
        </script>
        </body>
        </html>
        """
        blocks = extract_packed_js(html_sample)
        self.assertGreaterEqual(len(blocks), 1)
        self.assertIn("https://surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8", blocks[0])

    def test_proxy_initialization(self):
        async def _run():
            proxy = HLSLoopbackProxy("https://surrit.com/dummy/playlist.m3u8")
            self.assertEqual(proxy.port, 0)
            with patch.object(proxy, "preload_playlist", new=AsyncMock(return_value=0.0)):
                await proxy.start()
                try:
                    self.assertGreater(proxy.port, 1024)
                finally:
                    await proxy.stop()

        asyncio.run(_run())

    def test_proxy_blocks_legacy_ssrf_routes_and_omits_wildcard_cors(self):
        self.assertFalse(hasattr(HLSLoopbackProxy, "handle_segment_legacy"))
        self.assertFalse(hasattr(HLSLoopbackProxy, "handle_key_legacy"))

        async def _run():
            proxy = HLSLoopbackProxy("https://surrit.com/master/playlist.m3u8")

            async def fake_fetch(url, timeout=30):
                if url.endswith("master/playlist.m3u8"):
                    return SimpleNamespace(
                        status_code=200,
                        text='#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="enc.key"\n720p.m3u8\nseg0.ts\n',
                    )
                if url.endswith("720p.m3u8"):
                    return SimpleNamespace(status_code=200, text="#EXTM3U\nseg1.ts\n")
                if url.endswith("enc.key"):
                    return SimpleNamespace(status_code=200, content=b"0123456789abcdef")
                return SimpleNamespace(status_code=200, content=b"TSDATA")

            mock_fetch = AsyncMock(side_effect=fake_fetch)
            proxy._fetch_remote = mock_fetch

            async with TestClient(TestServer(proxy.app)) as client:
                r_seg_legacy = await client.get("/segment.ts?url=http://169.254.169.254/latest/meta-data/")
                self.assertEqual(r_seg_legacy.status, 404)

                r_key_legacy = await client.get("/key.bin?url=http://169.254.169.254/latest/meta-data/")
                self.assertEqual(r_key_legacy.status, 404)
                self.assertEqual(mock_fetch.await_count, 0)

                r_master = await client.get("/playlist.m3u8")
                self.assertEqual(r_master.status, 200)
                self.assertNotIn("Access-Control-Allow-Origin", r_master.headers)

                r_var = await client.get("/var_0.m3u8")
                self.assertEqual(r_var.status, 200)
                self.assertNotIn("Access-Control-Allow-Origin", r_var.headers)

                r_seg = await client.get("/seg_0.ts")
                self.assertEqual(r_seg.status, 200)
                self.assertNotIn("Access-Control-Allow-Origin", r_seg.headers)
                self.assertIn("Content-Disposition", r_seg.headers)

                r_key = await client.get("/key_0.bin")
                self.assertEqual(r_key.status, 200)
                self.assertNotIn("Access-Control-Allow-Origin", r_key.headers)

        asyncio.run(_run())

    def test_extract_packed_js_handles_escaped_quotes_and_backslashes(self):
        html_escaped_single = r"""
        <script>
        eval(function(p,a,c,k,e,d){return p}('0 1=\'https://surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8\';',2,2,'const|url'.split('|'),0,{}))
        </script>
        """
        blocks = extract_packed_js(html_escaped_single)
        self.assertEqual(len(blocks), 1)
        self.assertEqual(
            blocks[0],
            "const url='https://surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8';",
        )

        # Single-pass unescape must turn \\" inside '...' into \" (old chained replace dropped backslash)
        html_escaped_backslash = r"""
        <script>
        eval(function(p,a,c,k,e,d){return p}('0="1\\"2";',3,3,'a|b|c'.split('|'),0,{}))
        </script>
        """
        blocks2 = extract_packed_js(html_escaped_backslash)
        self.assertEqual(len(blocks2), 1)
        self.assertEqual(blocks2[0], r'a="b\"c";')

        # Escaped quotes combined with ',0,0,'...'.split('|')' inside p must not break matching
        html_nested_split = r"""
        <script>
        eval(function(p,a,c,k,e,d){return p}('0=\'x\',0,0,\'y\'.split(\'|\');0=1;',2,2,'a|b'.split('|'),0,{}))
        </script>
        """
        blocks3 = extract_packed_js(html_nested_split)
        self.assertEqual(len(blocks3), 1)
        self.assertEqual(blocks3[0], "a='x',a,a,'y'.split('|');a=b;")

    def test_unpack_dean_edwards_base36_and_base62(self):
        # Base 36: 'z' -> 35, '10' -> 36
        k36 = [f"w{i}" for i in range(37)]
        self.assertEqual(unpack_dean_edwards("0 z 10", 36, 37, k36), "w0 w35 w36")

        # Base 62: 'A' -> 36, 'Z' -> 61, '10' -> 62
        k62 = [f"k{i}" for i in range(63)]
        self.assertEqual(unpack_dean_edwards("0 A Z 10", 62, 63, k62), "k0 k36 k61 k62")

    def test_resolve_stream_target(self):
        meta = {
            "code": "SSIS-123",
            "m3u8_url": "https://surrit.com/uuid/playlist.m3u8",
            "stream_variants": {
                "480p": "https://surrit.com/uuid/480p/playlist.m3u8",
                "720p": "https://surrit.com/uuid/720p/playlist.m3u8",
                "1080p": "https://surrit.com/uuid/1080p/playlist.m3u8",
            },
        }
        self.assertEqual(missav_engine.resolve_stream_target(meta, "720p"), meta["stream_variants"]["720p"])
        self.assertEqual(missav_engine.resolve_stream_target(meta, "480p"), meta["stream_variants"]["480p"])
        self.assertEqual(missav_engine.resolve_stream_target(meta, "best"), meta["stream_variants"]["1080p"])

        meta_no_1080 = {
            "code": "SSIS-124",
            "m3u8_url": "https://surrit.com/uuid/playlist.m3u8",
            "stream_variants": {"720p": "https://surrit.com/uuid/720p/playlist.m3u8"},
        }
        self.assertEqual(missav_engine.resolve_stream_target(meta_no_1080, "best"), meta_no_1080["stream_variants"]["720p"])
        self.assertEqual(missav_engine.resolve_stream_target(meta_no_1080, "1080p"), meta_no_1080["m3u8_url"])

        with self.assertRaises(RuntimeError):
            missav_engine.resolve_stream_target({"code": "EMPTY", "stream_variants": {}}, "best")

    def test_build_output_paths(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            long_title = "A" * 100 + ':*?"<>|'
            meta = {
                "code": "SSIS-999",
                "title": long_title,
                "actresses": ["Actress: One?", "Actress Two", "Actress Three"],
            }
            out_dir, clean_name, out_mp4 = missav_engine.build_output_paths(
                meta, tmpdir, subfolder_by_actress=True
            )
            self.assertEqual(out_dir, os.path.join(os.path.abspath(tmpdir), "Actress One"))
            self.assertTrue(os.path.isdir(out_dir))
            self.assertTrue(clean_name.startswith("[SSIS-999] " + ("A" * 80)))
            self.assertIn("(Actress: One?, Actress Two)", clean_name)
            self.assertNotIn("Actress Three", clean_name)
            self.assertEqual(out_mp4, os.path.join(out_dir, f"{clean_name}.mp4"))

    def test_execute_download_callbacks_and_stop(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            progress_events = []
            proc_events = []

            fake_proc = MagicMock()
            fake_proc.returncode = 0
            fake_proc.stdout = _FakeStreamReader([
                b"Progress: 25.0% 12.5 MB/s 120.0 MB\n",
                b"Progress: 50.0% 15.0 MB/s 240.0 MB\n",
            ])
            fake_proc.wait = AsyncMock(return_value=0)
            out_mp4 = os.path.join(tmpdir, "vid.mp4")

            async def fake_exec(*cmd, **kwargs):
                Path(out_mp4).write_bytes(b"x")
                return fake_proc

            def only_n_m3u8(name, explicit_path=None):
                return r"C:\tools\N_m3u8DL-RE.exe" if "m3u8" in name.lower() else None

            with patch.object(missav_engine, "resolve_binary", side_effect=only_n_m3u8), \
                 patch.object(asyncio, "create_subprocess_exec", side_effect=fake_exec), \
                 patch.object(os.path, "getsize", return_value=20 * 1024 * 1024), \
                 patch.object(missav_engine, "Progress", side_effect=AssertionError("CLI Progress should not be used when on_progress is provided")):
                ok, path, _ = asyncio.run(
                    missav_engine.execute_download(
                        proxy_url="http://127.0.0.1:9999/playlist.m3u8",
                        output_dir=tmpdir,
                        filename="vid",
                        on_progress=progress_events.append,
                        on_process=proc_events.append,
                        should_stop=lambda: False,
                    )
                )

            self.assertTrue(ok)
            self.assertEqual(path, out_mp4)
            self.assertEqual(proc_events, [fake_proc, None])
            self.assertGreaterEqual(len(progress_events), 2)
            self.assertEqual(progress_events[-1]["pct"], 50.0)
            self.assertEqual(progress_events[-1]["speed"], "15.0 MB/s")
            self.assertEqual(progress_events[-1]["size"], "240.0 MB")

            # should_stop=True must kill process and return cleanly without FFmpeg fallback
            fake_proc_stop = MagicMock()
            fake_proc_stop.returncode = -1
            fake_proc_stop.stdout = _FakeStreamReader([b"10%\n"])
            fake_proc_stop.wait = AsyncMock(return_value=-1)
            proc_events_stop = []

            with patch.object(missav_engine, "resolve_binary", side_effect=only_n_m3u8), \
                 patch.object(asyncio, "create_subprocess_exec", new=AsyncMock(return_value=fake_proc_stop)):
                ok2, _, stats2 = asyncio.run(
                    missav_engine.execute_download(
                        proxy_url="http://127.0.0.1:9999/playlist.m3u8",
                        output_dir=tmpdir,
                        filename="vid_stop",
                        on_progress=lambda _d: None,
                        on_process=proc_events_stop.append,
                        should_stop=lambda: True,
                    )
                )
            self.assertFalse(ok2)
            self.assertTrue(stats2.get("stopped"))
            fake_proc_stop.kill.assert_called_once()
            self.assertEqual(proc_events_stop, [fake_proc_stop, None])

    def test_save_cover_and_nfo_uses_session_context_manager(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            fake_resp = SimpleNamespace(status_code=200, content=b"\xff\xd8\xff\xe0JPEGDATA")
            mock_session = MagicMock()
            mock_session.get.return_value = fake_resp
            mock_session.__enter__ = MagicMock(return_value=mock_session)
            mock_session.__exit__ = MagicMock(return_value=False)

            meta = {
                "code": "SSIS-123",
                "title": "Sample Title",
                "actresses": ["Actress One"],
                "cover_url": "https://cdn.example.com/poster.jpg",
                "page_url": "https://missav.ws/en/ssis-123",
                "release_date": "2026-01-01",
            }
            with patch.object(missav_engine.requests, "Session", return_value=mock_session):
                missav_engine.save_cover_and_nfo(meta, tmpdir, "[SSIS-123] Sample Title")

            mock_session.__enter__.assert_called_once()
            mock_session.__exit__.assert_called_once()
            self.assertTrue((Path(tmpdir) / "[SSIS-123] Sample Title-poster.jpg").exists())
            self.assertTrue((Path(tmpdir) / "[SSIS-123] Sample Title.nfo").exists())

    def test_fetch_missav_data_title_code_extraction(self):
        cases = [
            ("https://missav.ws/en/ssis-123", "Non-Stop Self-Play SSIS-123 Japanese Video", "SSIS-123"),
            ("https://missav.ws/en/fc2-ppv-1234567", "Amateur fc2-ppv-1234567 Special", "FC2-PPV-1234567"),
            ("https://missav.ws/en/ssis-123-uncensored", "SSIS-123-UNCENSORED Leak", "SSIS-123-UNCENSORED"),
            ("https://missav.ws/en/ipx-534", "Non-Stop Compilation", "IPX-534"),
        ]
        for target_url, og_title, expected_code in cases:
            fake_html = (
                f'<html><head><meta property="og:title" content="{og_title}"/></head>'
                '<body>https://cdn.surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8</body></html>'
            )
            mock_resp = SimpleNamespace(status_code=200, text=fake_html)
            mock_session = MagicMock()
            mock_session.get.return_value = mock_resp
            mock_session.__enter__ = MagicMock(return_value=mock_session)
            mock_session.__exit__ = MagicMock(return_value=False)

            with patch.object(missav_engine.requests, "Session", return_value=mock_session):
                data = fetch_missav_data(target_url)
            self.assertEqual(data["code"], expected_code)


class TestMissAVWave1TUIAndDownload(unittest.TestCase):
    def test_open_when_done_uses_shell_false_list_args(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state = missav_tui.AppState(default_output=tmpdir)
            state.settings["output_dir"] = tmpdir
            state.settings["folder_by_actress"] = False
            state.settings["save_metadata"] = False
            state.settings["open_when_done"] = True
            state.settings["play_when_done"] = False

            worker = missav_tui.WorkerPool(state)
            item = {"code": "SSIS-123", "title": "Test 'Quoted' & Video", "status": "Downloading"}
            fake_meta = {
                "code": "SSIS-123",
                "title": "Test 'Quoted' & Video",
                "actresses": [],
                "m3u8_url": "https://surrit.com/uuid/playlist.m3u8",
                "stream_variants": {"1080p": "https://surrit.com/uuid/1080p/playlist.m3u8"},
                "page_url": "https://missav.ws/en/ssis-123",
            }
            expected_out = os.path.join(os.path.abspath(tmpdir), "[SSIS-123] Test 'Quoted' & Video.mp4")
            Path(expected_out).write_bytes(b"0")

            fake_proxy = MagicMock()
            fake_proxy.port = 18080
            fake_proxy.total_duration_sec = 60.0
            fake_proxy.start = AsyncMock()
            fake_proxy.stop = AsyncMock()

            fake_proc = MagicMock()
            fake_proc.pid = 4321
            fake_proc.returncode = 0
            fake_proc.stdout = _FakeStreamReader([b"100%\n"])
            fake_proc.wait = AsyncMock(return_value=0)

            def fake_resolve(name, explicit_path=None):
                if "m3u8" in name.lower():
                    return r"C:\tools\N_m3u8DL-RE.exe"
                return None

            with patch.object(missav_tui, "fetch_missav_data", return_value=fake_meta), \
                 patch.object(missav_tui, "HLSLoopbackProxy", return_value=fake_proxy), \
                 patch.object(missav_tui, "resolve_binary", side_effect=fake_resolve), \
                 patch.object(missav_engine, "resolve_binary", side_effect=fake_resolve), \
                 patch.object(asyncio, "create_subprocess_exec", new=AsyncMock(return_value=fake_proc)), \
                 patch.object(os.path, "getsize", return_value=20 * 1024 * 1024), \
                 patch.object(missav_tui.subprocess, "Popen") as mock_popen:
                asyncio.run(worker._download_single_item(item))

            mock_popen.assert_called_once_with(
                ["explorer.exe", f"/select,{os.path.normpath(expected_out)}"],
                shell=False,
            )

    def test_start_queue_worker_atomic_guard_and_finally_reset(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state = missav_tui.AppState(default_output=tmpdir)
            worker = missav_tui.WorkerPool(state)

            entered = threading.Event()
            release = threading.Event()
            call_count = 0

            async def blocking_loop():
                nonlocal call_count
                call_count += 1
                entered.set()
                while not release.is_set():
                    await asyncio.sleep(0.01)

            with patch.object(worker, "_async_download_loop", side_effect=blocking_loop):
                worker.start_queue_worker()
                self.assertTrue(state.is_downloading)
                worker.start_queue_worker()
                self.assertTrue(entered.wait(timeout=2.0))
                release.set()
                worker.download_thread.join(timeout=2.0)

            self.assertEqual(call_count, 1)
            self.assertFalse(state.is_downloading)
            self.assertIsNone(worker.current_proc)
            self.assertIsNone(worker.current_proxy)
            self.assertIsNone(worker.current_target_item)

            # Exception in _async_download_loop must still reset state in finally
            async def failing_loop():
                raise RuntimeError("boom")

            with patch.object(worker, "_async_download_loop", side_effect=failing_loop):
                worker.start_queue_worker()
                worker.download_thread.join(timeout=2.0)

            self.assertFalse(state.is_downloading)
            self.assertFalse(state.is_paused)
            self.assertIsNone(state.active_download)
            self.assertIsNone(worker.current_proc)
            self.assertIsNone(worker.current_proxy)
            self.assertIsNone(worker.current_target_item)

    def test_ffmpeg_finalization_uses_shutil_move(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            # 1. missav_engine.execute_download FFmpeg fallback path
            out_mp4 = os.path.join(tmpdir, "sample.mp4")
            out_part = os.path.join(tmpdir, "sample.part.mp4")

            fake_proc = MagicMock()
            fake_proc.returncode = 0
            fake_proc.stderr = _FakeStreamReader([b"progress=end\n"])
            fake_proc.wait = AsyncMock(return_value=0)

            async def fake_exec_engine(*cmd, **kwargs):
                Path(out_part).write_bytes(b"x")
                return fake_proc

            def only_ffmpeg(name, explicit_path=None):
                return r"C:\tools\ffmpeg.exe" if name == "ffmpeg" else None

            with patch.object(missav_engine, "resolve_binary", side_effect=only_ffmpeg), \
                 patch.object(asyncio, "create_subprocess_exec", side_effect=fake_exec_engine), \
                 patch.object(os.path, "getsize", return_value=2 * 1024 * 1024), \
                 patch.object(missav_engine.shutil, "move") as mock_move, \
                 patch.object(missav_engine.os, "rename", side_effect=AssertionError("os.rename must not be called")):
                ok, path, _ = asyncio.run(
                    missav_engine.execute_download(
                        proxy_url="http://127.0.0.1:9999/playlist.m3u8",
                        output_dir=tmpdir,
                        filename="sample",
                    )
                )
            self.assertTrue(ok)
            self.assertEqual(path, out_mp4)
            mock_move.assert_called_once_with(out_part, out_mp4)

            # 2. missav_tui.WorkerPool._download_single_item FFmpeg fallback path
            state = missav_tui.AppState(default_output=tmpdir)
            state.settings["output_dir"] = tmpdir
            state.settings["folder_by_actress"] = False
            state.settings["save_metadata"] = False
            state.settings["open_when_done"] = False
            state.settings["play_when_done"] = False
            worker = missav_tui.WorkerPool(state)

            tui_out = os.path.join(os.path.abspath(tmpdir), "[IPX-001] Sample.mp4")
            tui_part = os.path.join(os.path.abspath(tmpdir), "[IPX-001] Sample.part.mp4")

            fake_meta = {
                "code": "IPX-001",
                "title": "Sample",
                "actresses": [],
                "m3u8_url": "https://surrit.com/uuid/playlist.m3u8",
                "stream_variants": {},
                "page_url": "https://missav.ws/en/ipx-001",
            }
            fake_proxy = MagicMock()
            fake_proxy.port = 18081
            fake_proxy.total_duration_sec = 60.0
            fake_proxy.start = AsyncMock()
            fake_proxy.stop = AsyncMock()

            fake_proc2 = MagicMock()
            fake_proc2.returncode = 0
            fake_proc2.stderr = _FakeStreamReader([b"progress=end\n"])
            fake_proc2.wait = AsyncMock(return_value=0)

            async def fake_exec_tui(*cmd, **kwargs):
                Path(tui_part).write_bytes(b"x")
                return fake_proc2

            with patch.object(missav_tui, "fetch_missav_data", return_value=fake_meta), \
                 patch.object(missav_tui, "HLSLoopbackProxy", return_value=fake_proxy), \
                 patch.object(missav_tui, "resolve_binary", side_effect=only_ffmpeg), \
                 patch.object(missav_engine, "resolve_binary", side_effect=only_ffmpeg), \
                 patch.object(asyncio, "create_subprocess_exec", side_effect=fake_exec_tui), \
                 patch.object(os.path, "getsize", return_value=2 * 1024 * 1024), \
                 patch.object(missav_engine.shutil, "move") as mock_move, \
                 patch.object(os, "rename", side_effect=AssertionError("os.rename must not be called")):
                asyncio.run(worker._download_single_item({"code": "IPX-001", "title": "Sample"}))

            mock_move.assert_called_once_with(tui_part, tui_out)

    def test_dead_fetch_poster_async_removed(self):
        self.assertFalse(hasattr(missav_tui.WorkerPool, "fetch_poster_async"))

    def test_suspend_and_resume_use_process_suspend_resume_access(self):
        mock_open = MagicMock(return_value=42)
        mock_close = MagicMock(return_value=1)
        mock_suspend = MagicMock(return_value=0)
        mock_resume = MagicMock(return_value=0)

        with patch.object(missav_tui.ctypes.windll.kernel32, "OpenProcess", mock_open), \
             patch.object(missav_tui.ctypes.windll.kernel32, "CloseHandle", mock_close), \
             patch.object(missav_tui.ctypes.windll.ntdll, "NtSuspendProcess", mock_suspend), \
             patch.object(missav_tui.ctypes.windll.ntdll, "NtResumeProcess", mock_resume):
            self.assertTrue(missav_tui.suspend_process(1234))
            self.assertTrue(missav_tui.resume_process(1234))

        self.assertEqual(mock_open.call_args_list[0].args, (0x0800, False, 1234))
        self.assertEqual(mock_open.call_args_list[1].args, (0x0800, False, 1234))

    def test_tui_clipboard_hotkey_ignores_non_jav_words_and_accepts_codes_and_urls(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            app = missav_tui.MissAVTUI(default_output=tmpdir)
            with patch.object(app.worker, "fetch_metadata_async") as mock_fetch:
                with patch.object(missav_tui, "get_windows_clipboard", return_value="state-of-the-art non-blocking"):
                    app.handle_input(b"c")
                self.assertEqual(len(app.state.queue), 0)
                self.assertEqual(app.state.status_type, "warning")

                with patch.object(missav_tui, "get_windows_clipboard", return_value="Check out SSIS-123"):
                    app.handle_input(b"c")
                with patch.object(missav_tui, "get_windows_clipboard", return_value="fc2-ppv-1234567"):
                    app.handle_input(b"c")
                with patch.object(missav_tui, "get_windows_clipboard", return_value="https://missav.ws/en/snos-334?ref=1"):
                    app.handle_input(b"c")

            queued_codes = [q["code"] for q in app.state.queue]
            self.assertEqual(queued_codes, ["SSIS-123", "FC2-PPV-1234567", "SNOS-334"])
            self.assertEqual(mock_fetch.call_count, 3)

    def test_put_metadata_cache_fifo_eviction_at_200(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state = missav_tui.AppState(default_output=tmpdir)
            for i in range(205):
                state.put_metadata_cache(f"CODE-{i:03d}", {"idx": i})

            self.assertEqual(len(state.metadata_cache), 200)
            for i in range(5):
                self.assertNotIn(f"CODE-{i:03d}", state.metadata_cache)
            for i in range(5, 205):
                self.assertIn(f"CODE-{i:03d}", state.metadata_cache)

            # Updating an existing key must not evict any entry
            state.put_metadata_cache("CODE-005", {"idx": 999})
            self.assertEqual(len(state.metadata_cache), 200)
            self.assertEqual(state.metadata_cache["CODE-005"]["idx"], 999)
            self.assertIn("CODE-006", state.metadata_cache)


class TestMissAVBlueprint14Hardening(unittest.TestCase):
    def test_unpack_dean_edwards_radix_16_and_32(self):
        k16 = [""] * 10 + ["TEN", "", "", "", "", "FIFTEEN", "SIXTEEN"]
        self.assertEqual(unpack_dean_edwards("a f 10", 16, len(k16), k16), "TEN FIFTEEN SIXTEEN")

        k32 = [""] * 31 + ["THIRTYONE", "THIRTYTWO"]
        self.assertEqual(unpack_dean_edwards("v 10", 32, len(k32), k32), "THIRTYONE THIRTYTWO")

    def test_build_output_paths_traversal_reserved_names_and_trailing_dots(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            base_abs = os.path.abspath(tmpdir)
            out_dir, fname, out_mp4 = missav_engine.build_output_paths(
                {"code": "CON", "title": "Title...", "actresses": [".."]},
                tmpdir,
                subfolder_by_actress=True,
            )
            self.assertEqual(os.path.commonpath([base_abs, os.path.abspath(out_dir)]), base_abs)
            self.assertEqual(os.path.commonpath([base_abs, os.path.abspath(out_mp4)]), base_abs)
            self.assertNotIn("..", os.path.relpath(out_dir, base_abs).split(os.sep))
            self.assertTrue(fname.startswith("[_CON]"))
            self.assertFalse(fname.endswith("."))

            out_dir2, _, _ = missav_engine.build_output_paths(
                {"code": "SSIS-001", "title": "Clean", "actresses": ["CON"]},
                tmpdir,
                subfolder_by_actress=True,
            )
            self.assertEqual(os.path.basename(out_dir2), "_CON")

            out_dir3, _, _ = missav_engine.build_output_paths(
                {"code": "SSIS-002", "title": "Clean", "actresses": ["Actress... "]},
                tmpdir,
                subfolder_by_actress=True,
            )
            self.assertEqual(os.path.basename(out_dir3), "Actress")

    def test_render_cards_and_search_escape_rich_markup(self):
        from rich.console import Console

        rec = Console(record=True, width=120, no_color=True)
        with tempfile.TemporaryDirectory() as tmpdir, patch.object(missav_engine, "console", rec):
            missav_engine.render_media_card(
                {
                    "code": "[SSIS-123]",
                    "title": "[Uncensored][1080p] [/bad]",
                    "actresses": ["[Actress]"],
                    "stream_variants": {},
                    "m3u8_url": "",
                },
                "best",
                16,
                "ffmpeg",
                tmpdir,
            )
            missav_engine.render_search_results(
                [{"code": "[A-1]", "title": "[/broken][bold", "url": "https://missav.ws/en/a-1"}],
                "[query][/bad]",
            )
        exported = rec.export_text()
        self.assertIn("[Uncensored][1080p]", exported)
        self.assertIn("[/broken][bold", exported)

    def test_missav_tui_settings_hotkeys_1_to_4_and_f_with_locking(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            app = missav_tui.MissAVTUI(default_output=tmpdir)
            app.state.set_pane("settings")
            saved_calls = []

            def fake_save(cfg):
                saved_calls.append(dict(cfg))

            with patch.object(missav_tui, "save_persistent_config", side_effect=fake_save):
                init_folder = app.state.settings["folder_by_actress"]
                app.handle_input(b"4")
                self.assertEqual(app.state.active_pane, "settings")
                self.assertEqual(app.state.settings["folder_by_actress"], not init_folder)

                app.handle_input(b"f")
                self.assertEqual(app.state.settings["folder_by_actress"], init_folder)

                init_res = app.state.settings["resolution"]
                app.handle_input(b"2")
                self.assertEqual(app.state.active_pane, "settings")
                self.assertNotEqual(app.state.settings["resolution"], init_res)

                init_threads = app.state.settings["threads"]
                app.handle_input(b"3")
                self.assertEqual(app.state.active_pane, "settings")
                self.assertNotEqual(app.state.settings["threads"], init_threads)

                app.handle_input(b"1")
                self.assertEqual(app.state.active_pane, "settings")
                self.assertEqual(app.state.modal_open, "settings_path")

            self.assertEqual(len(saved_calls), 4)

    def test_missav_tui_search_monotonic_sequencing_drops_stale_results(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state = missav_tui.AppState(default_output=tmpdir)
            worker = missav_tui.WorkerPool(state)

            slow_started = threading.Event()
            release_slow = threading.Event()
            fast_done = threading.Event()

            def fake_search(query, max_pages=6, doh_url=None, proxy=None):
                if query == "slow":
                    slow_started.set()
                    release_slow.wait(timeout=3.0)
                    return [{"code": "OLD-001", "title": "Old"}]
                return [{"code": "NEW-001", "title": "New"}]

            def fake_fetch_meta(_code):
                fast_done.set()

            with patch.object(missav_tui, "search_missav", side_effect=fake_search), \
                 patch.object(worker, "fetch_metadata_async", side_effect=fake_fetch_meta):
                worker.start_search("slow")
                t_slow = worker.search_thread
                self.assertTrue(slow_started.wait(timeout=2.0))

                worker.start_search("fast")
                t_fast = worker.search_thread
                t_fast.join(timeout=2.0)
                self.assertEqual(state.search_results[0]["code"], "NEW-001")

                release_slow.set()
                t_slow.join(timeout=2.0)

            self.assertEqual(len(state.search_results), 1)
            self.assertEqual(state.search_results[0]["code"], "NEW-001")

    def test_hls_proxy_binds_ephemeral_port_in_start_without_toctou(self):
        self.assertFalse(hasattr(HLSLoopbackProxy, "_find_free_port"))

        async def _run():
            proxy = HLSLoopbackProxy("https://surrit.com/dummy/playlist.m3u8")
            self.assertEqual(proxy.port, 0)
            with patch.object(proxy, "preload_playlist", new=AsyncMock(return_value=0.0)):
                await proxy.start()
                try:
                    self.assertGreater(proxy.port, 1024)
                finally:
                    await proxy.stop()

        asyncio.run(_run())

    def test_execute_download_accepts_short_clip_above_64kb(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            out_mp4 = os.path.join(tmpdir, "short.mp4")
            fake_proc = MagicMock()
            fake_proc.returncode = 0
            fake_proc.stdout = _FakeStreamReader([b"100%\n"])
            fake_proc.wait = AsyncMock(return_value=0)

            async def fake_exec(*_cmd, **_kwargs):
                Path(out_mp4).write_bytes(b"a" * (500 * 1024))
                return fake_proc

            def only_nm3u8(name, explicit_path=None):
                return r"C:\tools\N_m3u8DL-RE.exe" if "n_m3u8" in name.lower() or "n-m3u8" in name.lower() else None

            with patch.object(missav_engine, "resolve_binary", side_effect=only_nm3u8), \
                 patch.object(asyncio, "create_subprocess_exec", side_effect=fake_exec):
                ok, path, _ = asyncio.run(
                    missav_engine.execute_download(
                        proxy_url="http://127.0.0.1:9999/playlist.m3u8",
                        output_dir=tmpdir,
                        filename="short",
                    )
                )
            self.assertTrue(ok)
            self.assertEqual(path, out_mp4)

    def test_search_and_fetch_use_session_context_manager(self):
        search_resp = SimpleNamespace(status_code=200, text="<html></html>")
        fetch_resp = SimpleNamespace(
            status_code=200,
            text='<meta property="og:title" content="SSIS-123 Demo" />https://abc.surrit.com/12345678-1234-1234-1234-1234567890ab/playlist.m3u8',
        )

        sess_search = MagicMock()
        sess_search.__enter__.return_value = sess_search
        sess_search.get.return_value = search_resp

        sess_fetch = MagicMock()
        sess_fetch.__enter__.return_value = sess_fetch
        sess_fetch.get.return_value = fetch_resp

        with patch.object(missav_engine.requests, "Session", side_effect=[sess_search, sess_fetch]):
            missav_engine.search_missav("SSIS", max_pages=1)
            meta = missav_engine.fetch_missav_data("SSIS-123")

        self.assertEqual(meta["code"], "SSIS-123")
        sess_search.__enter__.assert_called_once()
        sess_search.__exit__.assert_called_once()
        sess_fetch.__enter__.assert_called_once()
        sess_fetch.__exit__.assert_called_once()


if __name__ == "__main__":
    unittest.main(verbosity=2)
