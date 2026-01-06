# Lesson 009: The PSSA Async Trap 

## The Problem
PSScriptAnalyzer (PSSA) can sometimes fail silently or return incomplete results if executed in an environment where it runs asynchronously or hits a timeout. Relying solely on PSSA for automated audits without checking if the engine actually finished can lead to a false sense of security.

## The Analogy
Asking a busy librarian for a book, and they just nod and walk away. You assume they are getting it, but they might have gotten distracted or forgotten. Unless you follow them, you might just sit there forever thinking the book doesn't exist.

## Serene Solution
1. **Synchronous Execution**: Always use `-ErrorAction Stop` and check the count of returned objects.
2. **Double-Check with Grep**: For critical "banned" patterns (like `Write-Host` or `Invoke-Expression`), always perform a manual string search using `grep_search` as a secondary safety net.
3. **Verify Engine State**: Ensure the `PSScriptAnalyzer` module is correctly imported before running the scan.

---
> "Trust the automated tools, but verify with the primitive ones."
