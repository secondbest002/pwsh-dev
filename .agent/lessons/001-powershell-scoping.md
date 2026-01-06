---
id: 001
date: 2026-01-03
title: The "Black Hole" Scope Bug in Module Auto-Discovery
tags: [powershell, module-design, bugs, scoping]
---

# 🐛 The Bug: Function Scope Isolation

## The Problem
When implementing "Auto-Discovery" in `Bootstrap.ps1`, we initially used a function `Initialize-EXModules` to loop through folders and dot-source (`.`) files.

```powershell
# BAD PATTERN
function Initialize-EXModules {
    foreach ($File in $Files) {
        . $File.FullName  # <--- Loads into FUNCTION SCOPE
    }
}
```

**The Issue**: PowerShell functions have their own scope. When you dot-source a file *inside* a function, the functions/variables defined in that file are created in the **Initialize-EXModules scope**. Once the function finishes, that scope follows garbage collection, and your functions disappear.

This caused `Show-EXHistory` (and others) to be "invisible" to the user, even though no error occurred during loading.

## 🛠️ The Solution: Discovery-Then-Load

We must separate **Discovery** (finding files) from **Loading** (executing them).

### 1. Discovery (Helper Function)
Create a function that *only* returns file objects.
```powershell
function Get-EXModuleFiles { ... return $Files }
```

### 2. Loading (Module Script Scope)
In the `.psm1` file, call the discovery function, but perform the `foreach` loop and dot-sourcing at the **Script Level** (Root level of `.psm1`).

```powershell
# CORRECT PATTERN (in .psm1)
$Files = Get-EXModuleFiles -Path $path
foreach ($File in $Files) {
    . $File.FullName  # <--- Loads into MODULE SCOPE (Exportable!)
}
```

## 💡 Analogy for Humans (Analogi untuk Manusia)
Bayangkan Anda sedang memasak di dapur umum (Script Scope). Jika Anda menyimpan bumbu di dalam laci terkunci milik pribadi (Function Scope), maka saat Anda selesai memasak dan pergi, bumbu itu akan ikut terkunci dan tidak bisa digunakan oleh koki lain yang datang kemudian. Agar semua bumbu bisa dipakai bersama, simpanlah di rak bumbu utama (Root Module Scope) yang bisa diakses siapa saja.

## ✅ Best Practice
- Never dot-source module files inside a helper function.
- Always ensure dot-sourcing happens in the `.psm1` root scope.
