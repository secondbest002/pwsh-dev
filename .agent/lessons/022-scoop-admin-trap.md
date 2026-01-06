# Lesson 022: Scoop Admin Installation Trap

## TL;DR (Non-Technical)
**Analogy**: *Scoop itu seperti instalasi aplikasi di folder pribadi (Documents/Downloads) — tidak perlu izin admin. Kalau kamu paksa install sebagai admin, dia malah menolak karena "ini bukan tempatku".*

## The Trap
Running `Bootstrap.ps1` or any script that installs Scoop while the terminal is running as **Administrator** causes installation to fail with:

```
Running the installer as administrator is disabled by default.
```

This is **BY DESIGN** — Scoop intentionally blocks admin installation for security reasons.

## The Solution
Add admin detection at the start of any provisioning script:

```powershell
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin) {
    Write-Host "⚠️  WARNING: Running as Administrator!" -ForegroundColor Red
    Write-Host "   Scoop cannot be installed in elevated terminals." -ForegroundColor Yellow
    Write-Host "   Please restart in a NORMAL (non-admin) terminal." -ForegroundColor Yellow
    return
}
```

## The Why
Scoop follows a **user-level installation model**:
- Installs to `~/scoop` (no UAC prompts)
- Avoids polluting system directories
- Reduces attack surface

This is philosophically different from Chocolatey (which prefers admin).

## References
- [Scoop GitHub Discussion #4882](https://github.com/ScoopInstaller/Scoop/discussions/4882)
- [Scoop FAQ](https://scoop.sh/)
