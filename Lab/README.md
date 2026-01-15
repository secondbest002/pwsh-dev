# 🧪 EmptyX Lab Environment

> "Dapur Percobaan" (The Test Kitchen)

This directory is for **experimentation**, **prototyping**, and **debugging**. Code here is isolated from your production environment but has access to the raw source code of your modules.

## 🚀 How to Use

### 1. Initialize the Lab
At the start of any script or session here, run:
```powershell
. "$PSScriptRoot\_Init.ps1"
```
This forces PowerShell to unload any installed versions of `EmptyX` modules and load the **local source code** from `..\Modules\`.

### 2. Create an Experiment
Make a folder for your task:
- `Lab/Feature-YouTube-Refactor/`
- `Lab/Debug-Memory-Leak/`

### 3. Tinker Safely
- Write messy code.
- Use `Write-Host` freely.
- Test crazy ideas.
- **Nothing here breaks your installed modules.**

### 4. Promotion
Once your experiment works:
1. Copy the logic to the actual module in `..\Modules\`.
2. Refactor to meet Quality Gates (Serene Design, Error Handling).
3. Delete or archive the experiment folder.

## ⚠️ Integrity Rules
- **NEVER** commit secrets or API keys in Lab files.
- **ALWAYS** check `_Init.ps1` if modules act clearly (it might need a reload).
