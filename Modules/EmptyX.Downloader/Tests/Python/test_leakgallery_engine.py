import json
import os
import sqlite3
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from unittest import mock

MODULE_ROOT = Path(__file__).resolve().parents[2]
LG_DIR = MODULE_ROOT / "Private" / "Engines" / "LeakGallery"
if str(LG_DIR) not in sys.path:
    sys.path.insert(0, str(LG_DIR))

import leakgallery_engine as lg  # noqa: E402


class FakeResponse:
    def __init__(
        self,
        status_code=200,
        json_data=None,
        text="",
        headers=None,
        chunks=None,
    ):
        self.status_code = status_code
        self._json_data = json_data
        self.text = text
        self.headers = headers or {}
        self._chunks = chunks if chunks is not None else []
        self.closed = False

    def json(self):
        if isinstance(self._json_data, Exception):
            raise self._json_data
        return self._json_data

    def iter_content(self, chunk_size=65536):
        for chunk in self._chunks:
            yield chunk

    def close(self):
        self.closed = True


class TestParseTarget(unittest.TestCase):
    def test_trending_with_numeric_segment_is_not_post(self):
        mode, params = lg.parse_target("https://leakgallery.com/trending-medias/2024")
        self.assertEqual(mode, "trending")
        self.assertEqual(params["period"], "2024")

    def test_trending_with_period_and_page(self):
        mode, params = lg.parse_target("https://leakgallery.com/trending-medias/Week/2")
        self.assertEqual(mode, "trending")
        self.assertEqual(params["period"], "Week")

    def test_most_liked_with_page_is_not_post(self):
        mode, params = lg.parse_target("https://leakgallery.com/most-liked/3")
        self.assertEqual(mode, "most-liked")
        self.assertEqual(params, {})

    def test_single_post_url(self):
        mode, params = lg.parse_target("https://leakgallery.com/arikytsya/12345")
        self.assertEqual(mode, "post")
        self.assertEqual(params, {"creator": "arikytsya", "post_id": "12345"})

    def test_user_profile_url_with_type_and_sort(self):
        mode, params = lg.parse_target("https://leakgallery.com/arikytsya/Videos/MostLiked")
        self.assertEqual(mode, "user")
        self.assertEqual(
            params,
            {"creator": "arikytsya", "type": "Videos", "sort": "MostLiked"},
        )

    def test_plain_creator_strips_at_sign(self):
        mode, params = lg.parse_target("  @arikytsya  ")
        self.assertEqual(mode, "user")
        self.assertEqual(params["creator"], "arikytsya")

    def test_direct_cdn_url_and_reserved_paths_and_trending_username(self):
        mode, params = lg.parse_target("https://cdn.leakgallery.com/content/1/file.mp4")
        self.assertEqual(mode, "direct")
        self.assertEqual(params["url"], "https://cdn.leakgallery.com/content/1/file.mp4")

        u_mode, u_params = lg.parse_target("trending_model")
        self.assertEqual(u_mode, "user")
        self.assertEqual(u_params["creator"], "trending_model")

        for bad in ["https://leakgallery.com/creators", "https://leakgallery.com/random", "https://leakgallery.com/"]:
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    lg.parse_target(bad)


class TestCleanFilename(unittest.TestCase):
    def test_strips_control_and_invalid_windows_chars(self):
        cleaned = lg.clean_filename('bad\x00\x1f\x7f:*?"<>|name.mp4')
        self.assertNotRegex(cleaned, r'[\x00-\x1f\x7f\\/*?:"<>|]')
        self.assertTrue(cleaned.endswith(".mp4"))

    def test_prefixes_windows_reserved_device_names(self):
        for reserved in ["CON", "prn.jpg", "AUX.mp4", "nul", "COM1.png", "lpt9.webm"]:
            with self.subTest(reserved=reserved):
                cleaned = lg.clean_filename(reserved)
                self.assertTrue(
                    cleaned.startswith("_"),
                    f"Expected reserved name {reserved!r} to be prefixed with '_', got {cleaned!r}",
                )

    def test_truncates_stem_to_120_preserving_extension(self):
        long_name = ("a" * 200) + ".mp4"
        cleaned = lg.clean_filename(long_name)
        stem, ext = os.path.splitext(cleaned)
        self.assertEqual(ext, ".mp4")
        self.assertLessEqual(len(stem), 120)


class TestThreadSafeClientAndRetry(unittest.TestCase):
    def test_thread_local_sessions_are_distinct_and_closed(self):
        created = []

        def fake_session_factory(*args, **kwargs):
            s = mock.MagicMock()
            created.append(s)
            return s

        with mock.patch.object(lg.requests, "Session", side_effect=fake_session_factory):
            client = lg.LeakGalleryClient()
            sessions = []

            def worker():
                sessions.append(client.session)

            t1 = threading.Thread(target=worker)
            t2 = threading.Thread(target=worker)
            t1.start()
            t2.start()
            t1.join()
            t2.join()

            self.assertEqual(len(sessions), 2)
            self.assertIsNot(sessions[0], sessions[1])
            client.close()
            for s in created:
                s.close.assert_called_once()

    def test_request_with_retry_handles_429_retry_after_and_succeeds(self):
        client = lg.LeakGalleryClient(delay=0)
        r429 = FakeResponse(status_code=429, headers={"Retry-After": "1"})
        r200 = FakeResponse(status_code=200, json_data={"medias": []})

        fake_session = mock.MagicMock()
        fake_session.get.side_effect = [r429, r200]

        with mock.patch.object(client, "_local", threading.local()):
            client._local.session = fake_session
            with mock.patch.object(lg.time, "sleep") as mock_sleep:
                resp = client._request_with_retry("https://api.leakgallery.com/test", max_attempts=3)
                self.assertIs(resp, r200)
                self.assertEqual(fake_session.get.call_count, 2)
                mock_sleep.assert_called_once()
                self.assertGreaterEqual(mock_sleep.call_args[0][0], 1.0)

    def test_request_with_retry_fails_fast_on_404(self):
        client = lg.LeakGalleryClient(delay=0)
        r404 = FakeResponse(status_code=404)
        fake_session = mock.MagicMock()
        fake_session.get.return_value = r404

        with mock.patch.object(client, "_local", threading.local()):
            client._local.session = fake_session
            with mock.patch.object(lg.time, "sleep") as mock_sleep:
                resp = client._request_with_retry("https://api.leakgallery.com/missing", max_attempts=3)
                self.assertEqual(resp.status_code, 404)
                self.assertEqual(fake_session.get.call_count, 1)
                mock_sleep.assert_not_called()

    def test_doh_fallback_chain_switches_resolver_on_transport_error(self):
        client = lg.LeakGalleryClient(doh_url=lg.DEFAULT_DOH, delay=0)
        r200 = FakeResponse(status_code=200, json_data={"medias": []})
        seen_doh = []

        def fake_get(url, **kwargs):
            seen_doh.append(kwargs.get("doh_url"))
            if len(seen_doh) == 1:
                raise ConnectionError("Could not resolve host via primary DoH")
            return r200

        fake_session = mock.MagicMock()
        fake_session.get.side_effect = fake_get

        with mock.patch.object(client, "_local", threading.local()):
            client._local.session = fake_session
            with mock.patch.object(lg.time, "sleep"):
                resp = client._request_with_retry("https://api.leakgallery.com/test", max_attempts=2)
                self.assertIs(resp, r200)
                self.assertGreaterEqual(len(seen_doh), 2)
                self.assertNotEqual(seen_doh[0], seen_doh[1])


class TestPaginationAndSinglePost(unittest.TestCase):
    def test_fetch_paginated_medias_sets_truncated_on_http_error(self):
        client = lg.LeakGalleryClient(delay=0)
        p1 = FakeResponse(
            status_code=200,
            json_data={"medias": [{"id": 1, "file_path": "content/a.jpg"}]},
        )
        p2 = FakeResponse(status_code=503)

        with mock.patch.object(client, "_request_with_retry", side_effect=[p1, p2]):
            items, truncated, last_error = client._fetch_paginated_medias(
                url_builder=lambda page: f"{lg.API_BASE}/profile/alice/{page}",
                max_pages=3,
                default_creator="alice",
            )
            self.assertEqual(len(items), 1)
            self.assertTrue(truncated)
            self.assertIsNotNone(last_error)

    def test_fetch_single_post_unescapes_html_and_parses_dom_without_watermark_only(self):
        client = lg.LeakGalleryClient(delay=0)
        html_body = (
            '<html><head>'
            '<meta property="og:video" content="https://cdn.leakgallery.com/content/1/vid_full.mp4?a=1&amp;b=2" />'
            '</head><body>'
            '<video><source src="https://cdn.leakgallery.com/content/1/vid_full.mp4?a=1&amp;b=2"></video>'
            '<img src="https://cdn.leakgallery.com/content/1/photo_hd.jpg" />'
            '<script>var x = "https:\\/\\/cdn.leakgallery.com\\/content\\/1\\/extra_clip.mp4";</script>'
            '</body></html>'
        )
        resp = FakeResponse(status_code=200, text=html_body)

        with mock.patch.object(client, "_request_with_retry", return_value=resp):
            items = client.fetch_single_post("alice", "999")
            urls = [it["url"] for it in items]
            self.assertIn("https://cdn.leakgallery.com/content/1/vid_full.mp4?a=1&b=2", urls)
            self.assertIn("https://cdn.leakgallery.com/content/1/photo_hd.jpg", urls)
            self.assertIn("https://cdn.leakgallery.com/content/1/extra_clip.mp4", urls)
            self.assertEqual(len(urls), len(set(urls)))


class TestDownloadIntegrityAndArchive(unittest.TestCase):
    def test_content_length_mismatch_retries_and_commits_atomically(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            client = lg.LeakGalleryClient(delay=0)
            truncated_resp = FakeResponse(
                status_code=200,
                headers={"Content-Length": "100"},
                chunks=[b"x" * 20],
            )
            full_resp = FakeResponse(
                status_code=200,
                headers={"Content-Length": "100"},
                chunks=[b"x" * 100],
            )

            with mock.patch.object(client, "_request_with_retry", side_effect=[truncated_resp, full_resp]):
                with mock.patch.object(lg.time, "sleep"):
                    progress = mock.MagicMock()
                    item = {
                        "id": "42",
                        "creator": "alice",
                        "url": "https://cdn.leakgallery.com/content/test.jpg",
                        "is_video": False,
                    }
                    ok, nbytes, fpath, err = lg.download_single_item(
                        item, out_dir, client, progress, 1, bytes_task_id=2
                    )
                    self.assertTrue(ok)
                    self.assertEqual(nbytes, 100)
                    self.assertIsNone(err)
                    self.assertTrue(Path(fpath).exists())
                    self.assertEqual(Path(fpath).stat().st_size, 100)
                    self.assertTrue(truncated_resp.closed)
                    self.assertTrue(full_resp.closed)
                    # Ensure no stray .part files remain
                    parts = list((out_dir / "alice").glob("*.part"))
                    self.assertEqual(parts, [])

    def test_sqlite_archive_skips_already_downloaded_item(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            out_dir.mkdir()
            archive_path = Path(tmp) / "lg_archive.sqlite"
            archive = lg.ArchiveDB(archive_path)
            archive.record("777", "alice", str(out_dir / "alice" / "777_a.jpg"), 2048)

            client = lg.LeakGalleryClient(delay=0)
            progress = mock.MagicMock()
            item = {
                "id": "777",
                "creator": "alice",
                "url": "https://cdn.leakgallery.com/content/a.jpg",
                "is_video": False,
            }
            with mock.patch.object(client, "_request_with_retry") as mock_req:
                ok, nbytes, _, err = lg.download_single_item(
                    item, out_dir, client, progress, 1, bytes_task_id=2, archive_db=archive
                )
                self.assertTrue(ok)
                self.assertEqual(nbytes, 0)
                self.assertIsNone(err)
                mock_req.assert_not_called()
            archive.close()

            # Verify SQLite schema directly
            conn = sqlite3.connect(archive_path)
            row = conn.execute("SELECT media_id, creator, file_size FROM items WHERE media_id='777'").fetchone()
            conn.close()
            self.assertEqual(row, ("777", "alice", 2048))

    def test_multi_media_single_post_records_distinct_archive_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            archive = lg.ArchiveDB(Path(tmp) / "lg_archive.sqlite")
            client = lg.LeakGalleryClient(delay=0)
            html_body = (
                '<img src="https://cdn.leakgallery.com/content/1/a.jpg" />'
                '<video><source src="https://cdn.leakgallery.com/content/1/b.mp4"></video>'
            )
            post_resp = FakeResponse(status_code=200, text=html_body)
            dl_a = FakeResponse(status_code=200, headers={"Content-Length": "10"}, chunks=[b"a" * 10])
            dl_b = FakeResponse(status_code=200, headers={"Content-Length": "20"}, chunks=[b"b" * 20])
            with mock.patch.object(client, "_request_with_retry", side_effect=[post_resp, dl_a, dl_b]):
                items = client.fetch_single_post("alice", "999")
                self.assertEqual(len(items), 2)
                progress = mock.MagicMock()
                results = [
                    lg.download_single_item(it, out_dir, client, progress, 1, archive_db=archive)
                    for it in items
                ]
            archive.close()
            self.assertTrue(all(r[0] and r[1] > 0 for r in results))
            self.assertTrue((out_dir / "alice" / "999_a.jpg").exists())
            self.assertTrue((out_dir / "alice" / "999_b.mp4").exists())

    def test_split_by_type_rate_limiter_size_filter_no_orphan_meta_and_416_recovery(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            creator_dir = out_dir / "alice" / "Videos"
            creator_dir.mkdir(parents=True, exist_ok=True)
            stale_part = creator_dir / ".77_clip.mp4.part"
            stale_part.write_bytes(b"stale-longer-than-remote")

            client = lg.LeakGalleryClient(delay=0)
            r416 = FakeResponse(status_code=416)
            r200 = FakeResponse(status_code=200, headers={"Content-Length": "8"}, chunks=[b"1234", b"5678"])
            limiter = lg.RateLimiter(1024)
            limiter.tokens = 0.0

            with mock.patch.object(client, "_request_with_retry", side_effect=[r416, r200]):
                with mock.patch.object(lg.time, "sleep") as mock_sleep:
                    progress = mock.MagicMock()
                    item = {
                        "id": "77",
                        "creator": "alice",
                        "url": "https://cdn.leakgallery.com/content/clip.mp4",
                        "is_video": True,
                    }
                    ok, nbytes, fpath, err = lg.download_single_item(
                        item, out_dir, client, progress, 1,
                        save_meta=True, resume=True, rate_limiter=limiter, split_by_type=True,
                    )
                    self.assertTrue(ok)
                    self.assertIsNone(err)
                    self.assertEqual(nbytes, 8)
                    self.assertEqual(Path(fpath), creator_dir / "77_clip.mp4")
                    self.assertTrue((creator_dir / "77_clip.meta.json").exists())
                    self.assertGreaterEqual(mock_sleep.call_count, 1)

            # Oversized item skipped by max_size_mb must not leave an orphan .meta.json
            big_resp = FakeResponse(status_code=200, headers={"Content-Length": str(5 * 1024 * 1024)}, chunks=[])
            with mock.patch.object(client, "_request_with_retry", return_value=big_resp):
                progress = mock.MagicMock()
                big_item = {
                    "id": "78",
                    "creator": "alice",
                    "url": "https://cdn.leakgallery.com/content/big.jpg",
                    "is_video": False,
                }
                ok, nbytes, _, _ = lg.download_single_item(
                    big_item, out_dir, client, progress, 1,
                    save_meta=True, split_by_type=True, max_size_mb=1.0,
                )
                self.assertTrue(ok)
                self.assertEqual(nbytes, 0)
                self.assertFalse((out_dir / "alice" / "Photos" / "78_big.meta.json").exists())


class TestMainIPCAndExitCodes(unittest.TestCase):
    def test_partial_failure_emits_v2_ipc_and_exits_1(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            json_path = Path(tmp) / "ipc.json"
            items = [
                {"id": "1", "creator": "alice", "url": "https://cdn.leakgallery.com/content/ok.jpg", "is_video": False},
                {"id": "2", "creator": "alice", "url": "https://cdn.leakgallery.com/content/bad.jpg", "is_video": False},
            ]

            def fake_download(item, output_dir, client, progress, task_id, **kwargs):
                if item["id"] == "1":
                    p = output_dir / "alice" / "1_ok.jpg"
                    p.parent.mkdir(parents=True, exist_ok=True)
                    p.write_bytes(b"a" * 50)
                    return True, 50, str(p), None
                return False, 0, "", "HTTP 404"

            argv = [
                "leakgallery_engine.py",
                "--output-dir", str(out_dir),
                "--json-file", str(json_path),
                "--threads", "2",
                "--delay", "0",
                "--", "alice",
            ]
            with mock.patch.object(sys, "argv", argv):
                with mock.patch.object(
                    lg.LeakGalleryClient,
                    "_fetch_paginated_medias",
                    return_value=(items, False, None),
                ):
                    with mock.patch.object(lg, "download_single_item", side_effect=fake_download):
                        with self.assertRaises(SystemExit) as ctx:
                            lg.main()
                        self.assertEqual(ctx.exception.code, 1)

            payload = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertFalse(payload["success"])
            self.assertTrue(payload["partial_success"])
            self.assertEqual(payload["total_downloaded"], 1)
            self.assertEqual(payload["total_failed"], 1)
            self.assertEqual(len(payload["failed_items"]), 1)
            self.assertEqual(payload["failed_items"][0]["id"], "2")

    def test_smart_update_zero_new_items_exits_0_with_up_to_date_ipc(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            arc_path = Path(tmp) / "lg_archive.sqlite"
            json_path = Path(tmp) / "ipc.json"
            arc = lg.ArchiveDB(arc_path)
            arc.record("10", "alice", str(out_dir / "alice" / "10_a.jpg"), 1024)
            arc.record("11", "alice", str(out_dir / "alice" / "11_b.jpg"), 1024)
            arc.close()

            p1 = FakeResponse(
                status_code=200,
                json_data={
                    "medias": [
                        {"id": 10, "file_path": "content/10_a.jpg"},
                        {"id": 11, "file_path": "content/11_b.jpg"},
                    ]
                },
            )
            argv = [
                "leakgallery_engine.py",
                "--output-dir", str(out_dir),
                "--archive", str(arc_path),
                "--smart-update",
                "--abort-after", "2",
                "--json-file", str(json_path),
                "--delay", "0",
                "--", "alice",
            ]
            with mock.patch.object(sys, "argv", argv):
                with mock.patch.object(lg.LeakGalleryClient, "_request_with_retry", return_value=p1):
                    with self.assertRaises(SystemExit) as ctx:
                        lg.main()
                    self.assertEqual(ctx.exception.code, 0)

            payload = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertTrue(payload["success"])
            self.assertTrue(payload["up_to_date"])
            self.assertEqual(payload["total_skipped"], 2)

    def test_invalid_since_date_exits_2_with_invalid_input(self):
        with tempfile.TemporaryDirectory() as tmp:
            json_path = Path(tmp) / "err.json"
            argv = [
                "leakgallery_engine.py",
                "--output-dir", str(Path(tmp) / "out"),
                "--since", "2026/01/01",
                "--json-file", str(json_path),
                "--", "alice",
            ]
            with mock.patch.object(sys, "argv", argv):
                with self.assertRaises(SystemExit) as ctx:
                    lg.main()
                self.assertEqual(ctx.exception.code, 2)
            payload = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertEqual(payload["error_category"], "INVALID_INPUT")

    def test_progress_columns_render_items_and_bytes_separately(self):
        item_col = lg._ItemOnlyColumn(lg.MofNCompleteColumn())
        bytes_col = lg._BytesOnlyColumn(lg.DownloadColumn())

        prog = lg.Progress()
        id_items = prog.add_task("items", total=4, completed=2, unit="items")
        id_bytes = prog.add_task("bytes", total=None, completed=2048, unit="bytes")
        t_items = next(t for t in prog.tasks if t.id == id_items)
        t_bytes = next(t for t in prog.tasks if t.id == id_bytes)

        self.assertEqual(item_col.render(t_items).plain.strip(), "2/4")
        self.assertEqual(bytes_col.render(t_items).plain, "")
        self.assertEqual(item_col.render(t_bytes).plain, "")
        self.assertIn("kb", bytes_col.render(t_bytes).plain.lower())


class TestBlueprint08Features(unittest.TestCase):
    def test_smart_update_aborts_pagination_after_n_archived_items(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = lg.ArchiveDB(Path(tmp) / "lg_archive.sqlite")
            for mid in ["101", "102", "103"]:
                archive.record(mid, "alice", f"/tmp/{mid}.jpg", 1024)

            client = lg.LeakGalleryClient(delay=0)
            p1 = FakeResponse(
                status_code=200,
                json_data={
                    "medias": [
                        {"id": 100, "file_path": "content/100.jpg"},
                        {"id": 101, "file_path": "content/101.jpg"},
                        {"id": 102, "file_path": "content/102.jpg"},
                    ]
                },
            )
            p2 = FakeResponse(
                status_code=200,
                json_data={"medias": [{"id": 103, "file_path": "content/103.jpg"}]},
            )
            with mock.patch.object(client, "_request_with_retry", side_effect=[p1, p2]) as m_req:
                items, truncated, err = client._fetch_paginated_medias(
                    url_builder=lambda page: f"{lg.API_BASE}/profile/alice/{page}",
                    max_pages=5,
                    default_creator="alice",
                    archive_db=archive,
                    smart_update=True,
                    abort_after=2,
                )
                # Should stop after page 1 because 101 and 102 were consecutive archived items
                self.assertEqual(m_req.call_count, 1)
                self.assertFalse(truncated)
                self.assertIsNone(err)
                self.assertEqual([str(i["id"]) for i in items], ["100"])
            archive.close()

    def test_http_range_resume_appends_to_existing_part_on_206(self):
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp)
            creator_dir = out_dir / "alice"
            creator_dir.mkdir(parents=True, exist_ok=True)
            # Pre-seed partial file matching resume path
            part_file = creator_dir / ".55_clip.mp4.part"
            part_file.write_bytes(b"hello")

            client = lg.LeakGalleryClient(delay=0)
            r206 = FakeResponse(
                status_code=206,
                headers={"Content-Length": "5", "Content-Range": "bytes 5-9/10"},
                chunks=[b"world"],
            )
            seen_headers = []

            def fake_req(url, **kwargs):
                seen_headers.append(kwargs.get("extra_headers"))
                return r206

            with mock.patch.object(client, "_request_with_retry", side_effect=fake_req):
                progress = mock.MagicMock()
                item = {
                    "id": "55",
                    "creator": "alice",
                    "url": "https://cdn.leakgallery.com/content/clip.mp4",
                    "is_video": True,
                }
                ok, nbytes, fpath, err = lg.download_single_item(
                    item, out_dir, client, progress, 1, bytes_task_id=2, resume=True
                )
                self.assertTrue(ok)
                self.assertEqual(err, None)
                self.assertEqual(seen_headers[0], {"Range": "bytes=5-"})
                self.assertEqual(Path(fpath).read_bytes(), b"helloworld")
                self.assertEqual(nbytes, 5)

    def test_parse_rate_limit_and_media_filters_and_templates_and_split_by_type(self):
        self.assertEqual(lg.parse_rate_limit("5M"), 5 * 1024 * 1024)
        self.assertEqual(lg.parse_rate_limit("500K"), 500 * 1024)
        self.assertIsNone(lg.parse_rate_limit(None))

        items = [
            {"id": "1", "creator": "alice", "likes": 10, "views": 100, "created_at": "2026-01-05T10:00:00Z", "is_video": False},
            {"id": "2", "creator": "alice", "likes": 50, "views": 500, "created_at": "2026-06-15T10:00:00Z", "is_video": True},
            {"id": "3", "creator": "alice", "likes": 80, "views": 900, "created_at": "2026-11-20T10:00:00Z", "is_video": True},
        ]
        filtered = lg.filter_items(
            items,
            min_likes=20,
            min_views=200,
            since="2026-02-01",
            until="2026-10-01",
            max_items=5,
        )
        self.assertEqual([i["id"] for i in filtered], ["2"])

        name = lg.render_filename_template(
            "{creator}_{id}_{date}.{ext}",
            {"id": "2", "creator": "alice", "created_at": "2026-06-15T10:00:00Z", "caption_title": "Test"},
            "clip.mp4",
            "mp4",
        )
        self.assertEqual(name, "alice_2_2026-06-15.mp4")

    def test_export_failed_items_txt_and_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            failed1 = [{
                "id": "9",
                "creator": "alice",
                "url": "https://cdn.leakgallery.com/content/9.mp4",
                "retry_target": "https://leakgallery.com/alice/9",
                "reason": "HTTP 404",
            }]
            failed2 = [{
                "id": "10",
                "creator": "alice",
                "url": "https://cdn.leakgallery.com/content/10.mp4",
                "retry_target": "https://leakgallery.com/alice/10",
                "reason": "HTTP 500",
            }]
            txt_path = Path(tmp) / "failed.txt"
            json_path = Path(tmp) / "failed.json"
            lg.export_failed_items(failed1, txt_path)
            lg.export_failed_items(failed1 + failed2, txt_path, append=True)
            lg.export_failed_items(failed1, json_path)
            lg.export_failed_items(failed2, json_path, append=True)

            lines = txt_path.read_text(encoding="utf-8").splitlines()
            self.assertEqual(lines, ["https://leakgallery.com/alice/9", "https://leakgallery.com/alice/10"])
            loaded = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertEqual([x["id"] for x in loaded], ["9", "10"])

    def test_search_creators_aggregates_stats(self):
        client = lg.LeakGalleryClient(delay=0)
        resp = FakeResponse(
            status_code=200,
            json_data={
                "medias": [
                    {"id": "1", "file_path": "content/1.jpg", "is_video": False, "likes": 40, "views": 400, "profile": {"username": "arikytsya"}},
                    {"id": "2", "file_path": "content/2.mp4", "is_video": True, "likes": 90, "views": 900, "profile": {"username": "arikytsya"}},
                    {"id": "3", "file_path": "content/3.jpg", "is_video": False, "likes": 10, "views": 100, "profile": {"username": "other"}},
                ]
            },
        )
        with mock.patch.object(client, "_request_with_retry", return_value=resp):
            results = client.search_creators("ari", max_pages=1)
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["creator"], "arikytsya")
            self.assertEqual(results[0]["total_items"], 2)
            self.assertEqual(results[0]["photos"], 1)
            self.assertEqual(results[0]["videos"], 1)
            self.assertEqual(results[0]["top_likes"], 90)


if __name__ == "__main__":
    unittest.main()
