---
id: 017
date: 2026-01-06
title: Start-Process Argument Quoting Trap
tags: [powershell, start-process, arguments, windows]
---

# 🐛 The Bug: Arguments with Spaces Get Split

## The Problem
When using `Start-Process -ArgumentList` with an array, strings containing spaces are NOT automatically quoted and get split into multiple arguments:

```powershell
# BAD PATTERN
$UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
$Args = @("--user-agent", $UserAgent, "https://example.com")
Start-Process -FilePath "yt-dlp" -ArgumentList $Args

# What happens: "--user-agent" becomes one arg, "Mozilla/5.0" another, "(Windows" another...
# yt-dlp sees: --user-agent Mozilla/5.0 (Windows NT 10.0; ...
# Error: "unrecognized arguments: (Windows NT 10.0;"
```

**The Issue**: Windows command-line parsing splits on spaces. The ArgumentList array doesn't auto-quote strings.

## 🛠️ The Solution: Explicit Quoting

Wrap strings containing spaces in escaped quotes:

```powershell
# CORRECT PATTERN
$UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
$Args = @("--user-agent", "`"$UserAgent`"", "https://example.com")
Start-Process -FilePath "yt-dlp" -ArgumentList $Args

# Now yt-dlp sees: --user-agent "Mozilla/5.0 (Windows NT 10.0; ..." (correctly quoted)
```

## 💡 Analogy (Analogi)
Bayangkan mengirim SMS dengan beberapa kata. Jika tidak pakai tanda kutip, penerima mungkin membaca "Saya" dan "pergi" sebagai dua pesan terpisah. Tanda kutip (`"..."`) menyatukan kata-kata menjadi satu kesatuan.

## Affected Patterns
Watch for these in your code:
- User-Agent strings
- File paths with spaces (e.g., `C:\Program Files\...`)
- Any CLI tool argument with spaces

## ✅ Best Practice
```powershell
# Before adding to ArgumentList:
$SafeArg = if ($Value -match '\s') { "`"$Value`"" } else { $Value }
$Args.Add($SafeArg)
```

## 🔍 Detection
Review all `Start-Process` calls with `-ArgumentList` for:
- User agent strings
- Paths that might contain spaces
- Any dynamic string values
