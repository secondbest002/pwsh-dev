#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for ig_followings.py (F-09).
"""

import http.cookiejar
import io
import os
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

import requests.cookies

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

import ig_followings  # noqa: E402


class _FakeInstaloader:
    last_instance = None

    def __init__(self):
        self.context = SimpleNamespace(
            _session=SimpleNamespace(cookies=requests.cookies.RequestsCookieJar()),
            username=None,
        )
        self.session_loaded = None
        _FakeInstaloader.last_instance = self

    def test_login(self):
        for c in self.context._session.cookies:
            if c.name == "sessionid":
                return "logged_in_user"
        return None

    def load_session_from_file(self, user, path):
        self.session_loaded = (user, path)


class TestIGFollowings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def test_parser_accepts_browser_cookies_flag(self):
        parser = ig_followings._build_parser()
        args = parser.parse_args(["nasa", "--browser-cookies", "firefox:ig-archive", "--json"])
        self.assertEqual(args.username, "nasa")
        self.assertEqual(args.browser_cookies, "firefox:ig-archive")
        self.assertTrue(args.json)

    def test_browser_cookies_loads_via_gallery_dl_and_fetches_followings(self):
        fake_cookie = http.cookiejar.Cookie(
            0, "sessionid", "abc123", None, False,
            ".instagram.com", True, True, "/", True, True, None,
            False, None, None, {},
        )
        fake_profile = SimpleNamespace(
            username="nasa",
            userid=42,
            followees=2,
            is_private=False,
            followed_by_viewer=True,
            get_followees=lambda: [SimpleNamespace(username="esa"), SimpleNamespace(username="spacex")],
        )

        with mock.patch("ig_followings.instaloader.Instaloader", _FakeInstaloader), \
             mock.patch("ig_followings.instaloader.Profile.from_username", return_value=fake_profile), \
             mock.patch("ig_followings.time.sleep"), \
             mock.patch("gallery_dl.cookies.load_cookies", return_value=[fake_cookie]) as m_load:
            result = ig_followings.get_followings(
                username="nasa",
                browser_cookies="firefox:ig-archive",
            )

        self.assertEqual(result, ["esa", "spacex"])
        m_load.assert_called_once_with(("firefox", "ig-archive", None, None, ".instagram.com"))
        self.assertEqual(_FakeInstaloader.last_instance.context.username, "logged_in_user")

    def test_cookies_file_takes_precedence_over_browser_cookies(self):
        cookie_file = Path(self.tmp.name) / "cookies.txt"
        cookie_file.write_text(
            "# Netscape HTTP Cookie File\n"
            ".instagram.com\tTRUE\t/\tTRUE\t2000000000\tsessionid\tfile_val\n",
            encoding="utf-8",
        )
        fake_profile = SimpleNamespace(
            username="nasa",
            userid=42,
            followees=1,
            is_private=False,
            followed_by_viewer=True,
            get_followees=lambda: [SimpleNamespace(username="esa")],
        )

        with mock.patch("ig_followings.instaloader.Instaloader", _FakeInstaloader), \
             mock.patch("ig_followings.instaloader.Profile.from_username", return_value=fake_profile), \
             mock.patch("ig_followings.time.sleep"), \
             mock.patch("gallery_dl.cookies.load_cookies") as m_load:
            result = ig_followings.get_followings(
                username="nasa",
                cookies_file=str(cookie_file),
                browser_cookies="chrome",
            )

        self.assertEqual(result, ["esa"])
        m_load.assert_not_called()
        self.assertEqual(
            _FakeInstaloader.last_instance.context._session.cookies.get("sessionid"),
            "file_val",
        )

    def test_browser_cookies_error_logs_guidance_and_continues_gracefully(self):
        captured_err = io.StringIO()
        with mock.patch("ig_followings.instaloader.Instaloader", _FakeInstaloader), \
             mock.patch("gallery_dl.cookies.load_cookies", side_effect=RuntimeError("DPAPI failure")), \
             mock.patch("ig_followings.instaloader.Profile.from_username", side_effect=ig_followings.instaloader.exceptions.LoginRequiredException("login")), \
             mock.patch("sys.stderr", captured_err):
            result = ig_followings.get_followings(
                username="nasa",
                browser_cookies="chrome",
            )
        self.assertEqual(result, [])
        self.assertIn("Failed to load browser cookies", captured_err.getvalue())
        self.assertIn("cookies.txt", captured_err.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)
