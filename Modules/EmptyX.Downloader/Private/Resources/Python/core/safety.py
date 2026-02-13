"""
Safety Module - EmptyX.Downloader
Implements the "Iron Dome" safety protocol for long-running Instagram operations.

Pillars:
1. Shadow Sentinel - Health check / Dead Man's Switch
2. Circadian Rhythms - Human-like sleep patterns
3. Digital Twin - Static fingerprint (handled by gallery-dl.conf)
4. Ghost Protocol - Session isolation (architectural, not in this file)
"""
import time
import random
import requests
from datetime import datetime, timedelta
from typing import Optional, Callable
import os


class ShadowSentinel:
    """
    The "Dead Man's Switch" - Health monitoring for long-running operations.
    
    Probes a control URL periodically. If it fails, signals immediate abort
    to prevent a temporary block from becoming a permanent ban.
    """
    
    # Instagram's own profile - always public, always available
    CONTROL_URL = "https://www.instagram.com/instagram/"
    
    def __init__(self, check_interval: int = 50):
        """
        Args:
            check_interval: Number of downloads between health checks
        """
        self.check_interval = check_interval
        self.download_count = 0
        self.last_check_time = datetime.now()
        self.is_healthy = True
        self.cooldown_until: Optional[datetime] = None
        
    def tick(self) -> bool:
        """
        Called after each download. Performs health check if interval reached.
        
        Returns:
            bool: True if healthy and should continue, False if must abort
        """
        self.download_count += 1
        
        # Check if we're in cooldown
        if self.cooldown_until and datetime.now() < self.cooldown_until:
            remaining = (self.cooldown_until - datetime.now()).total_seconds() / 60
            print(f"[ShadowSentinel] In cooldown. {remaining:.1f} minutes remaining.")
            return False
        
        if self.download_count >= self.check_interval:
            return self._perform_health_check()
        
        return True
    
    def _perform_health_check(self) -> bool:
        """
        Probe the control URL to verify Instagram is responding normally.
        """
        print(f"[ShadowSentinel] Performing health check (every {self.check_interval} downloads)...")
        self.download_count = 0
        self.last_check_time = datetime.now()
        
        try:
            headers = {
                "User-Agent": "Mozilla/5.0 (Linux; Android 13; SM-S908B) AppleWebKit/537.36 Chrome/120.0.6099.230 Mobile Safari/537.36"
            }
            response = requests.head(self.CONTROL_URL, headers=headers, timeout=15, allow_redirects=True)
            
            if response.status_code == 200:
                print("[ShadowSentinel] ✅ Health check passed.")
                self.is_healthy = True
                return True
            elif response.status_code == 429:
                print("[ShadowSentinel] ⚠️ RATE LIMITED (429). Entering 12-hour cooldown.")
                self._enter_cooldown(hours=12)
                return False
            elif response.status_code in (401, 403):
                print(f"[ShadowSentinel] 🛑 AUTH ERROR ({response.status_code}). Session may be compromised. ABORT.")
                self.is_healthy = False
                return False
            else:
                print(f"[ShadowSentinel] ⚠️ Unexpected status: {response.status_code}. Proceeding cautiously.")
                return True
                
        except requests.RequestException as e:
            print(f"[ShadowSentinel] ⚠️ Network error during health check: {e}")
            # Network errors are not necessarily Instagram's fault; continue cautiously
            return True
    
    def _enter_cooldown(self, hours: int):
        """Enter a cooldown period where no downloads should occur."""
        self.cooldown_until = datetime.now() + timedelta(hours=hours)
        self.is_healthy = False
        print(f"[ShadowSentinel] Cooldown until: {self.cooldown_until.strftime('%Y-%m-%d %H:%M')}")


class CircadianRhythm:
    """
    Human-like timing patterns - "Humans sleep and take breaks."
    
    Implements:
    - Deep Sleep: No activity during nighttime hours
    - Coffee Breaks: Random pauses every few hours
    """
    
    def __init__(
        self, 
        sleep_start_hour: int = 1,   # 1 AM
        sleep_end_hour: int = 7,     # 7 AM
        break_interval_hours: float = 4.0,
        break_duration_minutes: tuple = (15, 45)
    ):
        """
        Args:
            sleep_start_hour: Hour (0-23) when deep sleep begins
            sleep_end_hour: Hour (0-23) when deep sleep ends
            break_interval_hours: Hours between coffee breaks
            break_duration_minutes: (min, max) duration of breaks in minutes
        """
        self.sleep_start = sleep_start_hour
        self.sleep_end = sleep_end_hour
        self.break_interval = timedelta(hours=break_interval_hours)
        self.break_duration = break_duration_minutes
        self.last_break_time = datetime.now()
        self.session_start = datetime.now()
        
    def should_sleep(self) -> tuple[bool, Optional[int]]:
        """
        Check if we're in the deep sleep window.
        
        Returns:
            tuple: (should_sleep: bool, seconds_until_wake: Optional[int])
        """
        now = datetime.now()
        current_hour = now.hour
        
        # Handle overnight sleep (e.g., 1 AM to 7 AM)
        if self.sleep_start < self.sleep_end:
            in_sleep = self.sleep_start <= current_hour < self.sleep_end
        else:
            # Crosses midnight (e.g., 23:00 to 06:00)
            in_sleep = current_hour >= self.sleep_start or current_hour < self.sleep_end
        
        if in_sleep:
            # Calculate wake time
            wake_time = now.replace(hour=self.sleep_end, minute=0, second=0, microsecond=0)
            if wake_time <= now:
                wake_time += timedelta(days=1)
            seconds_until_wake = int((wake_time - now).total_seconds())
            return True, seconds_until_wake
        
        return False, None
    
    def should_take_break(self) -> tuple[bool, int]:
        """
        Check if it's time for a coffee break.
        
        Returns:
            tuple: (should_break: bool, break_duration_seconds: int)
        """
        now = datetime.now()
        time_since_break = now - self.last_break_time
        
        if time_since_break >= self.break_interval:
            duration_minutes = random.randint(*self.break_duration)
            return True, duration_minutes * 60
        
        return False, 0
    
    def take_break(self, duration_seconds: int):
        """Execute a break and reset the timer."""
        minutes = duration_seconds // 60
        print(f"[CircadianRhythm] ☕ Taking a {minutes}-minute coffee break...")
        time.sleep(duration_seconds)
        self.last_break_time = datetime.now()
        print("[CircadianRhythm] Break complete. Resuming operations.")
    
    def deep_sleep(self, seconds: int):
        """Execute deep sleep period."""
        hours = seconds / 3600
        wake_time = datetime.now() + timedelta(seconds=seconds)
        print(f"[CircadianRhythm] 🌙 Entering deep sleep for {hours:.1f} hours.")
        print(f"[CircadianRhythm] Will resume at: {wake_time.strftime('%Y-%m-%d %H:%M')}")
        time.sleep(seconds)
        print("[CircadianRhythm] Good morning! Resuming operations.")


class IronDome:
    """
    The unified safety controller that combines all safety pillars.
    
    Usage:
        dome = IronDome()
        
        for url in urls_to_download:
            if not dome.pre_download_check():
                break  # Safety triggered, abort mission
            
            download(url)
            
            if not dome.post_download_check():
                break  # Safety triggered, abort mission
    """
    
    def __init__(
        self,
        health_check_interval: int = 50,
        enable_sleep_mode: bool = True,
        enable_breaks: bool = True,
        sleep_start: int = 1,
        sleep_end: int = 7
    ):
        self.sentinel = ShadowSentinel(check_interval=health_check_interval)
        self.rhythm = CircadianRhythm(
            sleep_start_hour=sleep_start,
            sleep_end_hour=sleep_end
        )
        self.enable_sleep = enable_sleep_mode
        self.enable_breaks = enable_breaks
        self.total_downloads = 0
        self.session_start = datetime.now()
        
    def pre_download_check(self) -> bool:
        """
        Run before each download. Handles sleep and breaks.
        
        Returns:
            bool: True if safe to proceed, False if should abort
        """
        # Check deep sleep
        if self.enable_sleep:
            should_sleep, duration = self.rhythm.should_sleep()
            if should_sleep:
                self.rhythm.deep_sleep(duration)
        
        # Check coffee break
        if self.enable_breaks:
            should_break, duration = self.rhythm.should_take_break()
            if should_break:
                self.rhythm.take_break(duration)
        
        return True
    
    def post_download_check(self) -> bool:
        """
        Run after each download. Handles health monitoring.
        
        Returns:
            bool: True if healthy and should continue, False if must abort
        """
        self.total_downloads += 1
        return self.sentinel.tick()
    
    def get_status(self) -> dict:
        """Get current safety system status."""
        return {
            "total_downloads": self.total_downloads,
            "session_duration": str(datetime.now() - self.session_start),
            "health_status": "HEALTHY" if self.sentinel.is_healthy else "UNHEALTHY",
            "cooldown_until": self.sentinel.cooldown_until,
            "last_health_check": self.sentinel.last_check_time
        }


# ============================================================================
# TITANIUM CORE - TikTok-Specific Safety Extensions
# ============================================================================

class TikTokSentinel(ShadowSentinel):
    """TikTok-specific health monitoring sentinel."""
    
    CONTROL_URL = "https://www.tiktok.com/@tiktok"
    
    def __init__(self, check_interval: int = 25):
        super().__init__(check_interval)
        self.captcha_count = 0
        self.cobalt_failures = 0
        self.max_cobalt_failures = 5
    
    def _perform_health_check(self) -> bool:
        print(f"[TikTokSentinel] Health check (every {self.check_interval} downloads)...")
        self.download_count = 0
        self.last_check_time = datetime.now()
        
        try:
            headers = {"User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_1_2) AppleWebKit/605.1.15"}
            response = requests.head(self.CONTROL_URL, headers=headers, timeout=15, allow_redirects=True)
            
            final_url = response.url if hasattr(response, 'url') else self.CONTROL_URL
            if 'verify' in final_url.lower() or 'captcha' in final_url.lower():
                print("[TikTokSentinel] CAPTCHA REDIRECT. 6-hour cooldown.")
                self._enter_cooldown(hours=6)
                return False
            
            if response.status_code == 200:
                print("[TikTokSentinel] Health check passed.")
                self.is_healthy = True
                return True
            elif response.status_code == 429:
                print("[TikTokSentinel] RATE LIMITED (429). 6-hour cooldown.")
                self._enter_cooldown(hours=6)
                return False
            return True
        except requests.RequestException as e:
            print(f"[TikTokSentinel] Network error: {e}")
            return True
    
    def report_captcha(self) -> bool:
        self.captcha_count += 1
        if self.captcha_count >= 3:
            print("[TikTokSentinel] Too many captchas. 12-hour cooldown.")
            self._enter_cooldown(hours=12)
            return False
        return True
    
    def report_cobalt_failure(self):
        self.cobalt_failures += 1
        return self.cobalt_failures < self.max_cobalt_failures
    
    def reset_cobalt_failures(self):
        self.cobalt_failures = 0


class TitaniumDome:
    """Unified safety controller for TikTok operations."""
    
    def __init__(self, health_check_interval: int = 25, enable_sleep_mode: bool = True,
                 enable_breaks: bool = True, sleep_start: int = 2, sleep_end: int = 8,
                 scout_delay: tuple = (30, 90), harvest_delay: tuple = (3, 8)):
        self.sentinel = TikTokSentinel(check_interval=health_check_interval)
        self.rhythm = CircadianRhythm(sleep_start_hour=sleep_start, sleep_end_hour=sleep_end,
                                      break_interval_hours=2.0, break_duration_minutes=(10, 30))
        self.enable_sleep = enable_sleep_mode
        self.enable_breaks = enable_breaks
        self.scout_delay = scout_delay
        self.harvest_delay = harvest_delay
        self.total_scouts = 0
        self.total_harvests = 0
        self.session_start = datetime.now()
        self._last_scout_time = None
        self._last_harvest_time = None
    
    def can_proceed(self) -> bool:
        if self.sentinel.cooldown_until and datetime.now() < self.sentinel.cooldown_until:
            return False
        if self.enable_sleep:
            should_sleep, duration = self.rhythm.should_sleep()
            if should_sleep:
                self.rhythm.deep_sleep(duration)
        return self.sentinel.is_healthy
    
    def pre_scout_delay(self):
        if self._last_scout_time:
            elapsed = (datetime.now() - self._last_scout_time).total_seconds()
            required = random.uniform(*self.scout_delay)
            if elapsed < required:
                time.sleep(required - elapsed)
        if self.enable_breaks:
            should_break, duration = self.rhythm.should_take_break()
            if should_break:
                self.rhythm.take_break(duration)
        self._last_scout_time = datetime.now()
        self.total_scouts += 1
    
    def pre_harvest_check(self) -> bool:
        if not self.can_proceed():
            return False
        if self._last_harvest_time:
            elapsed = (datetime.now() - self._last_harvest_time).total_seconds()
            required = random.uniform(*self.harvest_delay)
            if elapsed < required:
                time.sleep(required - elapsed)
        self._last_harvest_time = datetime.now()
        return True
    
    def post_harvest_check(self, result) -> bool:
        self.total_harvests += 1
        if hasattr(result, 'method'):
            if result.method == 'cobalt' and result.success:
                self.sentinel.reset_cobalt_failures()
            elif result.method == 'yt-dlp' and not result.success:
                self.sentinel.report_cobalt_failure()
        return self.sentinel.tick()
    
    def report_captcha(self) -> bool:
        return self.sentinel.report_captcha()
    
    def get_status(self) -> dict:
        return {
            "total_scouts": self.total_scouts,
            "total_harvests": self.total_harvests,
            "session_duration": str(datetime.now() - self.session_start),
            "health_status": "HEALTHY" if self.sentinel.is_healthy else "UNHEALTHY",
            "cooldown_until": self.sentinel.cooldown_until,
            "captcha_count": self.sentinel.captcha_count,
            "cobalt_failures": self.sentinel.cobalt_failures
        }
