---
id: 008
date: 2026-01-05
title: The Export-ModuleMember Trap
tags: [powershell, module-design, bugs, exports]
---

# 🕸️ The Export-ModuleMember Trap

## The Anti-Pattern
Using `Export-ModuleMember` inside a dot-sourced `.ps1` file when your module uses a Manifest (`.psd1`).

```powershell
# BAD: Inside Private/InternalFunction.ps1
function Get-Something { ... }
Export-ModuleMember -Function Get-Something  # <--- 💀 POISON
```

## The Consequence
If **ANY** file executed during module import calls `Export-ModuleMember`, PowerShell switches to "Script Mode" logic for exports.
- **The Result**: The `FunctionsToExport` list in your `.psd1` manifest is **IGNORED**.
- **The Symptom**: Only the functions explicitly exported in code are visible. All other functions (even public ones) vanish.

## 💡 Analogy (Analogi untuk Manusia)
Bayangkan Anda membuat daftar tamu pesta (Manifest) berisi 50 orang. Tiba-tiba, satu tamu (Script) datang membawa kartu nama sendiri dan memberikannya ke penjaga pintu. Penjaga pintu kemudian **membuang daftar tamu Anda** dan hanya memperbolehkan orang yang punya kartu nama itu masuk.

## ✅ Best Practice
**Never** use `Export-ModuleMember` in code if you are using a Manifest.
- Control all exports solely via `FunctionsToExport` in the `.psd1` file.
- Keep your `.ps1` files pure (function definitions only).
