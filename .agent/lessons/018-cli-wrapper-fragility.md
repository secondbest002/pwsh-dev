# Lesson 018: CLI Wrapper Fragility Pattern

## The Trap

When wrapping external CLI tools (npm packages, system utilities like `yt-dlp`, `ffmpeg`, `gemini` CLI), the tool's API (command-line flags, output format) can change between versions **without warning**. Your wrapper code continues to "run" but produces unexpected results:

- Help text mixed with actual output
- Silent failures (empty responses)
- Garbled output where JSON was expected but text is returned
- "Unknown flag" warnings buried in stderr

### Real-World Example

```powershell
# GeminiCLI.ps1 used these flags (worked in v1.x):
$ArgsList = @("-p", " ", "--output-format", "json")

# After CLI update:
# - `-p` flag is DEPRECATED
# - `--output-format` flag NO LONGER EXISTS
# Result: Help text leaks into output, JSON parsing fails silently
```

---

## The Solution

### 1. Version Awareness
Check tool version or help output at runtime to detect API changes:

```powershell
# At module load or first use
$Version = & gemini --version 2>&1
Write-Verbose "[CLI Wrapper] Using gemini version: $Version"
```

### 2. Output Validation (Don't Assume Format)

```powershell
# Before: Assumed JSON output
$Result = $Output | ConvertFrom-Json

# After: Validate before parsing
if ($Output -match '^\s*\{') {
    $Result = $Output | ConvertFrom-Json
} else {
    Write-Warning "Unexpected output format - CLI may have been updated"
    # Fallback to text parsing
}
```

### 3. Graceful Degradation

```powershell
# Primary path fails -> fall back to alternative
try {
    $Result = Invoke-GeminiCLI @args
}
catch {
    Write-Warning "CLI mode failed, falling back to REST API"
    $Result = Invoke-GeminiAPI @args
}
```

### 4. Document CLI Version Assumptions

```powershell
# ╔══════════════════════════════════════════════════════════════════════════════╗
# ║  GeminiCLI.ps1 :: Wrapper for gemini-cli                                     ║
# ║  [UPDATED: 2026-01-06] Fixed for gemini-cli v2.x (removed deprecated flags)  ║
# ╚══════════════════════════════════════════════════════════════════════════════╝
```

---

## The Why

**Analogy:** Using a CLI wrapper with hardcoded flags is like writing a phone number on a napkin—it works perfectly until the number changes. A robust wrapper should be like a contacts app that detects when the number is disconnected and offers alternatives.

External CLI tools are:
- **Maintained by others** (you don't control releases)
- **Updated silently** (npm packages auto-update, system tools get patched)
- **Breaking in subtle ways** (deprecation warnings don't crash the code)

The symptoms are confusing: the process exits with code 0 (success), but the output is garbage. You'll waste hours debugging "your code" when the problem is the external tool changed.

---

## Prevention Checklist

- [ ] Add version logging at wrapper initialization
- [ ] Validate output format before parsing
- [ ] Implement fallback execution paths
- [ ] Document which CLI version the wrapper targets
- [ ] Set up integration tests that actually invoke the CLI
