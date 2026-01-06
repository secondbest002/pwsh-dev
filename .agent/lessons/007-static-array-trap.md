---
id: 007
date: 2026-01-05
title: The "Static Array" Trap in Dynamic Argument Building
tags: [powershell, arrays, bugs, arguments]
---

# 🐛 The Bug: Static Array `.Add()` Failure

## The Problem
When dynamically building command arguments in PowerShell, we initially used the common `@()` syntax with `.Add()`:

```powershell
# BAD PATTERN
$YtDlpArgs = @(
    "--get-id",
    "--flat-playlist"
)

if ($Limit -gt 0) {
    [void]$YtDlpArgs.Add("--playlist-items")  # <--- FAILS SILENTLY!
    [void]$YtDlpArgs.Add("1-$Limit")
}
```

**The Issue**: The `@()` syntax creates a **fixed-size array** (System.Object[]). This type does NOT have an `.Add()` method. PowerShell may silently fail or throw a confusing error, causing optional arguments to be completely ignored.

This caused the `-Limit` parameter in TikTok downloader to be silently ignored, making users download entire profiles instead of limited posts.

## 🛠️ The Solution: Use Generic List

For any situation where you need to dynamically build an array, use `[System.Collections.Generic.List[T]]`:

```powershell
# CORRECT PATTERN
$YtDlpArgs = [System.Collections.Generic.List[string]]::new()
$YtDlpArgs.Add("--get-id")
$YtDlpArgs.Add("--flat-playlist")

if ($Limit -gt 0) {
    $YtDlpArgs.Add("--playlist-items")  # <--- NOW WORKS!
    $YtDlpArgs.Add("1-$Limit")
}

# Execute with splatting (works with both arrays and lists)
& yt-dlp @YtDlpArgs
```

## 💡 Analogy for Humans (Analogi untuk Manusia)
Bayangkan Anda memiliki kotak makan dengan 4 sekat tetap (Static Array). Ketika Anda ingin menambah sekat kelima untuk makanan tambahan, kotak itu tidak bisa diperbesar. Namun jika Anda menggunakan tas belanja elastis (Generic List), Anda bisa terus menambah barang sebanyak yang Anda mau.

## ✅ Best Practice
- **Never** use `@()` + `.Add()` together.
- **Always** use `[System.Collections.Generic.List[T]]::new()` for dynamic argument building.
- **Test** optional parameters to ensure they take effect.

## ⚠️ Extended Trap: AddRange Type Casting (Added 2026-01-06)

When using `List[string].AddRange()`, you must **explicitly cast** the array:

```powershell
# BAD PATTERN - Throws MethodException
$Args = [System.Collections.Generic.List[string]]::new()
$Args.AddRange(@("--cookies", $Path))  # ❌ Object[] → IEnumerable[string] fails

# CORRECT PATTERN
$Args.AddRange([string[]]@("--cookies", $Path))  # ✅ Explicit cast works
```

**Why?** PowerShell's `@()` creates `Object[]`, but `AddRange` expects `IEnumerable[string]`. The cast forces the correct type.

## 🔍 Detection
Look for this anti-pattern in code reviews:
```powershell
$Array = @(...)       # Static array
$Array.Add(...)       # Trying to add = BUG!

# Also watch for:
$List.AddRange(@(...))  # Missing [string[]] cast = BUG!
```
