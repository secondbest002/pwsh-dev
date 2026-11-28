"""
Pre-flight Instagram Authentication Validator for EmptyX.Downloader.
Validates Netscape cookie files, browser session locks/App-Bound Encryption caveats,
.venv vs global gallery-dl versions, and optional --simulate --range 1-1 live checks.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from typing import Any, Dict, List, Optional, Tuple
import urllib.parse

from .config import config
from .engines.instagram import scrub_secrets


SUPPORTED_BROWSERS = {"chrome", "firefox", "edge", "brave", "opera", "vivaldi"}
CHROMIUM_PROCESS_MAP = {
    "chrome": "chrome.exe",
    "edge": "msedge.exe",
    "brave": "brave.exe",
    "opera": "opera.exe",
    "vivaldi": "vivaldi.exe",
}
NETSCAPE_HEADERS = (
    "# netscape http cookie file",
    "# http cookie file",
)
TRACKED_COOKIE_NAMES = ("sessionid", "ds_user_id", "csrftoken")
EXPIRY_WARN_DAYS = 7.0
_VERSION_RE = re.compile(r"(\d+(?:\.\d+)+)")


def parse_browser_spec(browser_spec: Optional[str]) -> Tuple[Optional[str], Optional[str]]:
    """Split '<browser>:<profile>' into (browser, profile)."""
    raw = (browser_spec or "").strip()
    if not raw:
        return (None, None)
    if ":" in raw:
        browser, profile = raw.split(":", 1)
        return (browser.strip().lower() or None, profile.strip() or None)
    return (raw.lower(), None)


def _is_instagram_domain(domain: str) -> bool:
    clean = domain.strip().lower().lstrip(".")
    return clean == "instagram.com" or clean.endswith(".instagram.com")


def _mask_user_id(uid: Optional[str]) -> Optional[str]:
    if not uid:
        return None
    if len(uid) <= 4:
        return "*" * len(uid)
    if len(uid) <= 6:
        return f"{uid[:2]}****{uid[-1:]}"
    return f"{uid[:4]}****{uid[-2:]}"


def validate_netscape_cookies(
    cookie_path: str,
    now_ts: Optional[float] = None,
) -> Dict[str, Any]:
    """Validate Netscape cookies.txt structure, required IG cookies, and sessionid expiry without leaking secrets."""
    current_ts = time.time() if now_ts is None else float(now_ts)
    warnings: List[str] = []
    errors: List[str] = []

    result: Dict[str, Any] = {
        "is_valid": False,
        "has_netscape_header": False,
        "has_sessionid": False,
        "has_ds_user_id": False,
        "has_csrftoken": False,
        "ds_user_id": None,
        "ds_user_id_masked": None,
        "cookie_expires_in_days": None,
        "cookie_expires_in_hours": None,
        "warnings": warnings,
        "errors": errors,
    }

    if not cookie_path or not os.path.isfile(cookie_path):
        errors.append(f"Cookie file not found: {cookie_path}")
        return result

    try:
        with open(cookie_path, "r", encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except OSError as exc:
        errors.append(f"Unable to read cookie file '{cookie_path}': {exc}")
        return result

    first_non_empty = next((ln.strip() for ln in lines if ln.strip()), "")
    if not first_non_empty or not first_non_empty.lower().startswith(NETSCAPE_HEADERS):
        errors.append("Invalid or missing Netscape HTTP Cookie File header.")
        return result

    result["has_netscape_header"] = True
    found_cookies: Dict[str, int] = {}
    found_values: Dict[str, str] = {}
    malformed_lines = 0

    for raw_line in lines:
        line = raw_line.strip()
        if not line:
            continue

        if line.lower().startswith("#httponly_"):
            line = line[len("#HttpOnly_"):]
        elif line.startswith("#"):
            continue

        parts = line.split("\t")
        if len(parts) < 7:
            malformed_lines += 1
            continue

        domain, _flag, _path, _secure, exp_raw, name, value = parts[:7]
        if not _is_instagram_domain(domain):
            continue

        cookie_name = name.strip()
        if cookie_name not in TRACKED_COOKIE_NAMES:
            continue

        if not value.strip():
            continue

        try:
            exp_ts = int(float(exp_raw.strip() or "0"))
        except ValueError:
            exp_ts = 0

        if cookie_name not in found_cookies:
            found_cookies[cookie_name] = exp_ts
            found_values[cookie_name] = value.strip()
        else:
            prev_ts = found_cookies[cookie_name]
            if exp_ts == 0 and prev_ts == 0:
                continue
            if exp_ts > prev_ts:
                found_cookies[cookie_name] = exp_ts
                found_values[cookie_name] = value.strip()

    if malformed_lines > 0:
        warnings.append(f"Ignored {malformed_lines} malformed cookie line(s) in Netscape file.")

    result["has_sessionid"] = "sessionid" in found_cookies
    result["has_ds_user_id"] = "ds_user_id" in found_cookies
    result["has_csrftoken"] = "csrftoken" in found_cookies

    raw_uid = found_values.get("ds_user_id", "")
    if raw_uid and re.fullmatch(r"\d+", raw_uid):
        result["ds_user_id"] = raw_uid
        result["ds_user_id_masked"] = _mask_user_id(raw_uid)

    if not result["has_ds_user_id"]:
        warnings.append("Missing recommended '.instagram.com' cookie 'ds_user_id'.")
    if not result["has_csrftoken"]:
        warnings.append("Missing recommended '.instagram.com' cookie 'csrftoken'.")

    if not result["has_sessionid"]:
        errors.append("Missing required '.instagram.com' cookie 'sessionid'.")
        return result

    session_exp = found_cookies["sessionid"]
    if session_exp > 0:
        days_left = round((session_exp - current_ts) / 86400.0, 2)
        hours_left = round((session_exp - current_ts) / 3600.0, 2)
        result["cookie_expires_in_days"] = days_left
        result["cookie_expires_in_hours"] = hours_left
        if session_exp <= current_ts:
            errors.append("Instagram 'sessionid' cookie has expired.")
            return result
        if days_left <= EXPIRY_WARN_DAYS:
            warnings.append(
                f"Instagram 'sessionid' cookie expires in {days_left:.1f} day(s); refresh cookies soon."
            )
    else:
        warnings.append("Instagram 'sessionid' cookie has session-only expiration (0).")

    result["is_valid"] = True
    return result


def get_running_processes() -> List[str]:
    """Return lowercase running process image names on Windows."""
    if sys.platform != "win32":
        return []
    try:
        proc = subprocess.run(
            ["tasklist", "/FO", "CSV", "/NH"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=5,
            check=False,
        )
        names: List[str] = []
        for line in (proc.stdout or "").splitlines():
            line = line.strip()
            if not line or line.startswith("INFO:"):
                continue
            if line.startswith('"'):
                img = line.split('"', 2)[1].strip().lower()
                if img:
                    names.append(img)
        return names
    except Exception:
        return []


def check_browser_session(
    browser_spec: str,
    running_processes: Optional[List[str]] = None,
) -> Dict[str, Any]:
    """Validate browser session name and emit Windows Chromium lock/App-Bound Encryption caveats."""
    browser, profile = parse_browser_spec(browser_spec)
    warnings: List[str] = []
    errors: List[str] = []

    if not browser or browser not in SUPPORTED_BROWSERS:
        errors.append(
            f"Unsupported browser '{browser_spec}'. Supported: {', '.join(sorted(SUPPORTED_BROWSERS))}."
        )
        return {
            "is_valid": False,
            "browser": browser,
            "browser_profile": profile,
            "warnings": warnings,
            "errors": errors,
        }

    if browser in CHROMIUM_PROCESS_MAP:
        proc_list = [p.lower() for p in (get_running_processes() if running_processes is None else running_processes)]
        target_proc = CHROMIUM_PROCESS_MAP[browser]
        if target_proc in proc_list:
            warnings.append(
                f"Chromium browser '{browser}' ({target_proc}) is currently running; Windows SQLite cookie locks may prevent extraction."
            )
        warnings.append(
            f"Windows Chromium ({browser}) uses v127+ App-Bound Encryption (DPAPI) and SQLite locks; prefer a dedicated Firefox profile ('Set-IGAuth -Browser firefox') or exported cookies.txt ('Set-IGAuth -CookiePath')."
        )

    return {
        "is_valid": True,
        "browser": browser,
        "browser_profile": profile,
        "warnings": warnings,
        "errors": errors,
    }


def _read_binary_version(binary_path: Optional[str]) -> Optional[str]:
    if not binary_path or not os.path.isfile(binary_path):
        return None
    try:
        proc = subprocess.run(
            [binary_path, "--version"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
            check=False,
        )
        first_line = ((proc.stdout or "") + "\n" + (proc.stderr or "")).strip().splitlines()
        if first_line:
            match = _VERSION_RE.search(first_line[0])
            if match:
                return match.group(1)
    except Exception:
        return None
    return None


def _parse_version_tuple(version_str: Optional[str]) -> Optional[Tuple[int, ...]]:
    if not version_str:
        return None
    try:
        return tuple(int(part) for part in version_str.split("."))
    except ValueError:
        return None


def resolve_gallery_dl_versions() -> Dict[str, Any]:
    """Compare module .venv gallery-dl version against global PATH gallery-dl."""
    env_bin_dir = Path(sys.executable).parent
    exe_name = "gallery-dl.exe" if sys.platform == "win32" else "gallery-dl"
    venv_candidate = env_bin_dir / exe_name
    venv_path = str(venv_candidate) if venv_candidate.is_file() else None
    venv_version = _read_binary_version(venv_path)

    global_candidate = shutil.which("gallery-dl")
    global_path = None
    if global_candidate and (not venv_path or os.path.normcase(global_candidate) != os.path.normcase(venv_path)):
        global_path = global_candidate
    global_version = _read_binary_version(global_path)

    warnings: List[str] = []
    if not venv_path:
        warnings.append("Module .venv gallery-dl binary not found; run 'Update-DLTools' or 'Initialize-DLPython'.")
    elif global_version and venv_version and global_version != venv_version:
        g_tuple = _parse_version_tuple(global_version)
        v_tuple = _parse_version_tuple(venv_version)
        if g_tuple and v_tuple and g_tuple > v_tuple:
            warnings.append(
                f"Global PATH gallery-dl ({global_version}) is newer than module .venv gallery-dl ({venv_version}). Run 'Update-DLTools' (dl-update)."
            )
        else:
            warnings.append(
                f"Global PATH gallery-dl ({global_version}) differs from module .venv gallery-dl ({venv_version})."
            )

    return {
        "venv_path": venv_path,
        "venv_version": venv_version,
        "global_path": global_path,
        "global_version": global_version,
        "warnings": warnings,
    }


def _normalize_target_url(target: str) -> str:
    clean = (target or "instagram").strip()
    if clean.startswith(("http://", "https://")):
        return clean
    clean = clean.lstrip("@").strip("/") or "instagram"
    parsed = urllib.parse.quote(clean, safe="._")
    return f"https://www.instagram.com/{parsed}/"


def run_online_check(
    gallery_dl_bin: str,
    cookies_file: Optional[str] = None,
    browser_spec: Optional[str] = None,
    target: str = "instagram",
    config_path: Optional[Path] = None,
) -> Dict[str, Any]:
    """Execute lightweight gallery-dl --simulate --range 1-1 check without leaking secrets."""
    if not gallery_dl_bin or not os.path.isfile(gallery_dl_bin):
        return {
            "passed": False,
            "exit_code": 1,
            "message": "Module .venv gallery-dl binary is unavailable for online check.",
        }

    cfg_path = config_path if config_path is not None else (Path(__file__).resolve().parent.parent / "gallery-dl.conf")
    cmd = [gallery_dl_bin]
    if cfg_path.is_file():
        cmd.extend(["--config", str(cfg_path)])

    cmd.extend([
        "--simulate",
        "--range",
        "1-1",
        "-o",
        "extractor.instagram.include=posts",
    ])

    if cookies_file:
        cmd.extend(["--cookies", cookies_file])
    elif browser_spec:
        cmd.extend(["--cookies-from-browser", browser_spec])

    cmd.append(_normalize_target_url(target))

    env = os.environ.copy()
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"

    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=30,
            env=env,
            check=False,
        )
        combined = ((proc.stdout or "") + "\n" + (proc.stderr or "")).strip()
        scrubbed = scrub_secrets(combined)
        first_err = next((ln.strip() for ln in scrubbed.splitlines() if ln.strip()), "")
        return {
            "passed": proc.returncode == 0,
            "exit_code": proc.returncode,
            "message": "Online simulate check passed." if proc.returncode == 0 else (first_err or f"gallery-dl exited with code {proc.returncode}"),
        }
    except subprocess.TimeoutExpired:
        return {
            "passed": False,
            "exit_code": 1,
            "message": "Online simulate check timed out after 30s.",
        }
    except Exception as exc:
        return {
            "passed": False,
            "exit_code": 1,
            "message": scrub_secrets(f"Online simulate check failed: {exc}"),
        }


def _resolve_effective_auth(
    cookies_file: Optional[str],
    browser_cookies: Optional[str],
    anonymous: bool,
) -> Tuple[str, Optional[str], Optional[str]]:
    if cookies_file:
        return ("CookieFile", cookies_file, None)
    if browser_cookies:
        return ("Browser", None, browser_cookies)
    if anonymous:
        return ("Anonymous", None, None)

    if config is not None:
        config.load()
        cfg_cookie = config.get("InstagramCookiePath")
        cfg_browser = config.get("InstagramBrowser")
        if cfg_cookie and os.path.isfile(cfg_cookie):
            return ("CookieFile", cfg_cookie, None)
        if cfg_browser:
            return ("Browser", None, cfg_browser)

    return ("Anonymous", None, None)


def check_auth(
    cookies_file: Optional[str] = None,
    browser_cookies: Optional[str] = None,
    anonymous: bool = False,
    online: bool = False,
    target: str = "instagram",
    skip_binary_check: bool = False,
    now_ts: Optional[float] = None,
    running_processes: Optional[List[str]] = None,
    min_cookie_hours: Optional[float] = None,
) -> Dict[str, Any]:
    """Run local and optional online pre-flight authentication diagnostics."""
    kind, eff_cookie, eff_browser = _resolve_effective_auth(cookies_file, browser_cookies, anonymous)

    warnings: List[str] = []
    errors: List[str] = []
    is_valid = False
    has_sessionid = False
    has_ds_user_id = False
    has_csrftoken = False
    ds_user_id: Optional[str] = None
    ds_user_id_masked: Optional[str] = None
    cookie_expires_in_days: Optional[float] = None
    cookie_expires_in_hours: Optional[float] = None
    browser_name: Optional[str] = None
    browser_profile: Optional[str] = None

    if kind == "CookieFile":
        cookie_res = validate_netscape_cookies(eff_cookie or "", now_ts=now_ts)
        is_valid = cookie_res["is_valid"]
        has_sessionid = cookie_res["has_sessionid"]
        has_ds_user_id = cookie_res["has_ds_user_id"]
        has_csrftoken = cookie_res["has_csrftoken"]
        ds_user_id = cookie_res["ds_user_id"]
        ds_user_id_masked = cookie_res["ds_user_id_masked"]
        cookie_expires_in_days = cookie_res["cookie_expires_in_days"]
        cookie_expires_in_hours = cookie_res["cookie_expires_in_hours"]
        warnings.extend(cookie_res["warnings"])
        errors.extend(cookie_res["errors"])
        if (
            min_cookie_hours is not None
            and cookie_expires_in_hours is not None
            and cookie_expires_in_hours < float(min_cookie_hours)
        ):
            is_valid = False
            errors.append(
                f"Instagram 'sessionid' expires in {cookie_expires_in_hours:.1f}h (minimum required: {float(min_cookie_hours):.0f}h)."
            )
        auth_mode = f"Cookie File ({eff_cookie})"
    elif kind == "Browser":
        browser_res = check_browser_session(eff_browser or "", running_processes=running_processes)
        is_valid = browser_res["is_valid"]
        browser_name = browser_res["browser"]
        browser_profile = browser_res["browser_profile"]
        warnings.extend(browser_res["warnings"])
        errors.extend(browser_res["errors"])
        auth_mode = f"Browser Session ({eff_browser})"
    else:
        auth_mode = "None (Public Anonymous)"
        warnings.append("Running in Anonymous Mode (no cookies/browser session configured). Stories, Highlights, and private profiles require authentication.")

    bin_info = (
        {"venv_path": None, "venv_version": None, "global_path": None, "global_version": None, "warnings": []}
        if skip_binary_check
        else resolve_gallery_dl_versions()
    )
    if not skip_binary_check:
        warnings.extend(bin_info["warnings"])
        if not bin_info["venv_path"]:
            is_valid = False

    online_checked = False
    online_passed: Optional[bool] = None
    if online and is_valid:
        online_checked = True
        gdl_bin = bin_info["venv_path"] or resolve_gallery_dl_versions()["venv_path"] or ""
        online_res = run_online_check(
            gallery_dl_bin=gdl_bin,
            cookies_file=eff_cookie,
            browser_spec=eff_browser,
            target=target,
        )
        online_passed = bool(online_res["passed"])
        if not online_passed:
            is_valid = False
            errors.append(scrub_secrets(online_res["message"]))

    if ds_user_id:
        session_key = f"uid:{ds_user_id}"
    elif kind == "CookieFile" and eff_cookie:
        session_key = f"cookies:{os.path.basename(eff_cookie)}"
    elif eff_browser:
        session_key = f"browser:{eff_browser.strip().lower()}"
    else:
        session_key = "anonymous"

    return {
        "is_valid": is_valid,
        "session_key": session_key,
        "auth_kind": kind,
        "auth_mode": auth_mode,
        "cookie_path": eff_cookie,
        "browser": eff_browser,
        "browser_name": browser_name,
        "browser_profile": browser_profile,
        "has_sessionid": has_sessionid,
        "has_ds_user_id": has_ds_user_id,
        "has_csrftoken": has_csrftoken,
        "ds_user_id": ds_user_id,
        "ds_user_id_masked": ds_user_id_masked,
        "cookie_expires_in_days": cookie_expires_in_days,
        "cookie_expires_in_hours": cookie_expires_in_hours,
        "venv_gallery_dl_path": bin_info["venv_path"],
        "venv_gallery_dl_version": bin_info["venv_version"],
        "global_gallery_dl_version": bin_info["global_version"],
        "online_checked": online_checked,
        "online_check_passed": online_passed,
        "warnings": [scrub_secrets(w) for w in warnings],
        "errors": [scrub_secrets(e) for e in errors],
    }


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="EmptyX Instagram Pre-Flight Auth Validator")
    parser.add_argument("--cookies", help="Explicit Netscape cookies.txt path")
    parser.add_argument("--browser-cookies", help="Browser spec (<browser> or <browser>:<profile>)")
    parser.add_argument("--anonymous", action="store_true", help="Evaluate anonymous mode explicitly")
    parser.add_argument("--online", action="store_true", help="Run live --simulate --range 1-1 check")
    parser.add_argument("--target", default="instagram", help="Target account/URL for --online check")
    parser.add_argument("--skip-binary-check", action="store_true", help="Skip gallery-dl binary version check")
    parser.add_argument("--min-cookie-hours", type=float, default=None, help="Minimum required sessionid lifetime in hours")
    parser.add_argument("--json", action="store_true", help="Emit JSON output")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    report = check_auth(
        cookies_file=args.cookies,
        browser_cookies=args.browser_cookies,
        anonymous=args.anonymous,
        online=args.online,
        target=args.target,
        skip_binary_check=args.skip_binary_check,
        min_cookie_hours=args.min_cookie_hours,
    )
    if args.json:
        print(json.dumps(report, indent=2, ensure_ascii=False))
    else:
        status = "VALID" if report["is_valid"] else "INVALID"
        print(f"Auth Status : {status}")
        print(f"Auth Mode   : {report['auth_mode']}")
        if report["cookie_expires_in_days"] is not None:
            print(f"Expires In  : {report['cookie_expires_in_days']} day(s)")
        for warn in report["warnings"]:
            print(f"[Warning] {warn}")
        for err in report["errors"]:
            print(f"[Error] {err}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
