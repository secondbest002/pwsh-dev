# Lesson 037: yt-dlp Python Interface Type Safety

## The Trap
When wrapping `yt-dlp` in a Python backend, it's tempting to pass CLI-formatted strings directly into its internal API options. For instance, the CLI accepts `--download-sections "*01:05:00-01:10:00"`.
However, mapping these directly to `opts["download_ranges"]` in Python causes a fatal `TypeError: '<' not supported between instances of 'str' and 'int'`.
This happens because the Python API `yt_dlp.utils.download_range_func` operates purely on integer seconds, expecting the wrapper to have pre-parsed all string-based timings.

## The Solution
Never pass raw CLI string arguments into yt-dlp's internal python API functions. Unpack and parse them first.

```python
from yt_dlp.utils import download_range_func, parse_duration

# Raw strings from CLI wrapper (e.g. "01:05:00" or "120")
start_str = "01:05:00"
end_str = "01:10:00"

# Must parse fully to seconds before invoking yt-dlp internals
start_sec = parse_duration(start_str) if start_str else 0
end_sec = parse_duration(end_str) if end_str else float('inf')

opts["download_ranges"] = download_range_func(None, [(start_sec, end_sec)])
opts["force_keyframes_at_cuts"] = True
```

## The Why
`yt-dlp`'s primary interface is the CLI, where its `argparse` automatically sanitizes and builds the necessary functions payload before the payload enters the `YoutubeDL` engine. When bypassing the CLI via the Python API, you bypass that built-in sanitization layer. You assume the responsibility of converting all human-readable configurations into machine-native data types.
