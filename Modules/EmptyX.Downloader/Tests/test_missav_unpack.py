#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
test_missav_unpack.py :: Unit tests for MissAV engine components
"""

import sys
from pathlib import Path

# Ensure UTF-8 output encoding
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

# Add JAV engine directory to sys.path
engine_dir = Path(__file__).resolve().parent.parent / "Private" / "Engines" / "JAV"
sys.path.insert(0, str(engine_dir))

from missav_engine import (
    unpack_dean_edwards,
    extract_packed_js,
    normalize_missav_url,
    HLSLoopbackProxy
)


def test_normalize_missav_url():
    url, code = normalize_missav_url("SSIS-123")
    assert "ssis-123" in url and ("missav.ws" in url or "missav.com" in url), f"Expected missav url, got {url}"
    assert code == "SSIS-123", f"Expected SSIS-123, got {code}"

    url2, code2 = normalize_missav_url("https://missav.com/en/fc2-ppv-1234567")
    assert code2 == "FC2-PPV-1234567", f"Expected FC2-PPV-1234567, got {code2}"

    url3, code3 = normalize_missav_url("https://missav.ai/dm13/ipx-534")
    assert code3 == "IPX-534", f"Expected IPX-534, got {code3}"
    print("[+] test_normalize_missav_url passed")


def test_unpack_dean_edwards():
    # Standard Dean Edwards test payload
    p = '0 1="2";'
    a = 3
    c = 3
    k = ["var", "source", "https"]
    unpacked = unpack_dean_edwards(p, a, c, k)
    assert unpacked == 'var source="https";', f"Unexpected unpack: {unpacked}"
    print("[+] test_unpack_dean_edwards passed")


def test_extract_packed_js():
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
    assert len(blocks) >= 1, "Failed to extract packed block"
    assert "https://surrit.com/3910c2c5-3bb4-4cf5-b168-b7eb14dbe159/playlist.m3u8" in blocks[0]
    print("[+] test_extract_packed_js passed")


def test_proxy_initialization():
    proxy = HLSLoopbackProxy("https://surrit.com/dummy/playlist.m3u8")
    assert proxy.port > 1024, f"Invalid port: {proxy.port}"
    print(f"[+] test_proxy_initialization passed (bound port {proxy.port})")


if __name__ == "__main__":
    print("Running MissAV Engine Unit Tests...")
    test_normalize_missav_url()
    test_unpack_dean_edwards()
    test_extract_packed_js()
    test_proxy_initialization()
    print("\nAll MissAV Engine Unit Tests PASSED!")
