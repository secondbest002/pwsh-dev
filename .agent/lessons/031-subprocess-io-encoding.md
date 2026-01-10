# Lesson 031: Subprocess IO Encoding

## The Trap

When invoking Python as a subprocess from PowerShell on Windows, the default encoding is `cp1252` (Windows-1252), which **does not support Unicode** characters like NerdFont icons.

```
UnicodeEncodeError: 'charmap' codec can't encode character '\U000f01c7'
```

This occurs even when your terminal supports Unicode, because Python's stdout uses the system's default encoding.

## The Solution

**Pattern 1: Set Environment Variable (PowerShell side)**
```powershell
$env:PYTHONIOENCODING = "utf-8"
python my_script.py
```

**Pattern 2: Python Console Configuration**
```python
from rich.console import Console
console = Console(legacy_windows=False)  # Force VT100 mode
```

**Pattern 3: Global Environment (Bootstrap)**
```powershell
[Environment]::SetEnvironmentVariable("PYTHONIOENCODING", "utf-8", "User")
```

## The Why

Windows still defaults to legacy code pages for console I/O. Python inherits this when started as a subprocess. The `PYTHONIOENCODING` environment variable overrides this behavior, allowing proper UTF-8 output with full Unicode support.

> "Unicode is easy until you cross process boundaries." — Lesson from encoding hell
