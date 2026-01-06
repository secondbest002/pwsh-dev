---
id: 003
date: 2026-01-03
title: The Monolith Trap: Logic vs. Interface Separation
tags: [powershell, architecture, refactoring, testing]
---

# 🏗️ The Bug: Monolithic Script Rot

## The Problem
In `EmptyX.Sage` (and early `EmptyX.Core`), we encountered files like `AIEngine.ps1` that were 600+ lines long. They contained:
1.  API connection logic.
2.  User interface (Read-Host, Write-Host).
3.  Error handling.
4.  Data parsing.

**The Issue**:
- **Untestable**: You can't test "API Logic" without triggering "User Interface". Pester tests hang waiting for `Read-Host`.
- **Fragile**: Changing the UI breaks the Logic, and vice versa.

## 🛠️ The Solution: Public/Private Split

We adopted the **Enterprise Scaffolding** pattern.

### 1. Private (The Engine)
Hidden in `Private/`. Pure logic. input -> output. No `Write-Host`.
```powershell
# Private/Get-SageCompletion.ps1
function Get-SageCompletion {
    param($Prompt)
    # Returns [PSCustomObject]
}
```

### 2. Public (The Interface)
Visible in `Public/`. Handles user interaction and rendering.
```powershell
# Public/Ask-Sage.ps1
function Invoke-GeminiAsk {
    $Response = Get-SageCompletion -Prompt $Input
    Write-SereneLog $Response # UI handling
}
```

## 💡 Analogy for Humans (Analogi untuk Manusia)
Bayangkan Anda memiliki satu laci raksasa untuk menyimpan baju, alat makan, dan dokumen penting sekaligus (Monolith). Saat Anda butuh satu kaus kaki, Anda harus membongkar seluruh isi laci. Dengan memisahkan **Private** (Gudang belakang/Mesin) dan **Public** (Pajangan toko/Antarmuka), Anda bisa mengganti dekorasi toko tanpa harus memindahkan mesin di gudang belakang.

## ✅ Best Practice
- **Rule of 200**: If a file exceeds 200 lines, check if it mixes Logic and UI.
- **Testability**: If you can't run the function in Pester without mocking user input, it's too coupled.
