<#
.SYNOPSIS
    Menyinkronkan snapshot source code bersih dari semua workspace aktif AirLock ke Google Drive (AirLock-AutoAudit).

.DESCRIPTION
    Mengumpulkan file teks/kode murni, struktur direktori, serta git status & git log terbaru dari
    @tauri-mcp-hub, @cs16 (termasuk cs16-game, cs16-client, customization; mengecualikan skins & aset biner),
    dan @powershell ke folder _snapshot masing-masing di Google Drive.

    Jika Google Drive for Desktop belum berjalan, script akan otomatis menyalakannya dan menunggu
    sampai drive Google Drive ter-mount (kecuali -NoAutoStartDrive digunakan).

.EXAMPLE
    Sync-AirLockAuditMirror.ps1
.EXAMPLE
    Sync-AirLockAuditMirror.ps1 -CloseDriveAfter
.EXAMPLE
    Sync-AirLockAuditMirror.ps1 -DryRun
#>
[CmdletBinding()]
param(
    [string]$DriveRoot,
    [string[]]$Workspaces = @('tauri-mcp-hub', 'cs16', 'powershell'),
    [switch]$NoAutoStartDrive,
    [switch]$CloseDriveAfter,
    [switch]$DryRun,
    [int]$MaxFileSizeKB = 250,
    [int]$MaxChunkSizeKB = 1500
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Find-GoogleDriveAuditRoot {
    param([string]$ExplicitRoot)
    if ($ExplicitRoot) {
        if (Test-Path -LiteralPath $ExplicitRoot) { return $ExplicitRoot }
        return $null
    }

    $candidates = @('My Drive', 'Drive Saya')
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' }
    foreach ($d in $drives) {
        foreach ($sub in $candidates) {
            $path = Join-Path (Join-Path $d.Root $sub) 'AirLock-AutoAudit'
            if (Test-Path -LiteralPath $path) {
                return $path
            }
        }
    }
    return $null
}

function Start-GoogleDriveIfNeeded {
    param([int]$TimeoutSeconds = 90)

    $existing = Find-GoogleDriveAuditRoot -ExplicitRoot $DriveRoot
    if ($existing) { return $existing }

    if ($NoAutoStartDrive) {
        throw "Folder 'AirLock-AutoAudit' di Google Drive tidak ditemukan. Pastikan Google Drive for Desktop sudah menyala."
    }

    $proc = Get-Process -Name 'GoogleDriveFS' -ErrorAction SilentlyContinue
    if (-not $proc) {
        $exe = Get-ChildItem -Path 'C:\Program Files\Google\Drive File Stream' -Recurse -Filter 'GoogleDriveFS.exe' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1 -ExpandProperty FullName

        if (-not $exe) {
            throw "GoogleDriveFS.exe tidak ditemukan di 'C:\Program Files\Google\Drive File Stream'. Jalankan Google Drive for Desktop secara manual atau gunakan parameter -DriveRoot."
        }

        Write-Host "[Drive] Menyalakan Google Drive for Desktop..." -ForegroundColor Cyan
        Start-Process -FilePath $exe | Out-Null
    } else {
        Write-Host "[Drive] Google Drive for Desktop sudah berjalan, menunggu mount folder AirLock-AutoAudit..." -ForegroundColor Cyan
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        $found = Find-GoogleDriveAuditRoot -ExplicitRoot $DriveRoot
        if ($found) {
            Write-Host "[Drive] Terhubung ke: $found" -ForegroundColor Green
            return $found
        }
    }

    throw "Timeout ($TimeoutSeconds detik) menunggu folder 'AirLock-AutoAudit' muncul di Google Drive. Pastikan akun Google Drive sudah login dan sinkron."
}

function Test-IsBinaryFile {
    param([string]$FilePath)
    try {
        $fs = [System.IO.File]::OpenRead($FilePath)
        try {
            $len = [Math]::Min(4096, [int]$fs.Length)
            if ($len -eq 0) { return $false }
            $buf = New-Object byte[] $len
            $null = $fs.Read($buf, 0, $len)
            for ($i = 0; $i -lt $len; $i++) {
                if ($buf[$i] -eq 0) { return $true }
            }
            return $false
        } finally {
            $fs.Dispose()
        }
    } catch {
        return $true
    }
}

function Get-GitSummary {
    param([string]$RepoPath)
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        return "(git tidak tersedia)"
    }
    Push-Location $RepoPath
    try {
        $isGit = (git rev-parse --is-inside-work-tree 2>$null)
        if ($LASTEXITCODE -ne 0 -or $isGit -ne 'true') {
            return "(bukan repository git)"
        }
        $branch = (git rev-parse --abbrev-ref HEAD 2>$null) -join "`n"
        $status = (git status --short --untracked-files=no --ignore-submodules=all 2>$null) -join "`n"
        if (-not $status) { $status = "(clean tracked working tree)" }
        $log = (git log -n 20 --oneline 2>$null) -join "`n"
        $fence = '```'
        return "### Branch`n$branch`n`n### Git Status`n$fence`n$status`n$fence`n`n### Recent Commits (20)`n$fence`n$log`n$fence`n"
    } finally {
        Pop-Location
    }
}

function Export-WorkspaceSnapshot {
    param(
        [hashtable]$Config,
        [string]$TargetSnapshotDir,
        [int]$MaxFileBytes,
        [int]$MaxChunkBytes
    )

    $name = $Config.Name
    $root = $Config.RootPath
    if (-not (Test-Path -LiteralPath $root)) {
        Write-Warning "[$name] Path tidak ditemukan: $root (dilewati)"
        return
    }

    Write-Host "[$name] Memindai $root ..." -ForegroundColor Yellow

    $allowedExts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($e in $Config.Extensions) { [void]$allowedExts.Add($e) }

    $excludeDirNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($d in $Config.ExcludeDirNames) { [void]$excludeDirNames.Add($d) }

    $excludeRelPrefixes = @()
    if ($Config.ContainsKey('ExcludeRelPrefixes')) {
        $excludeRelPrefixes = $Config.ExcludeRelPrefixes | ForEach-Object { $_.Replace('/', '\').Trim('\') }
    }

    $excludeFileNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($Config.ContainsKey('ExcludeFileNames')) {
        foreach ($f in $Config.ExcludeFileNames) { [void]$excludeFileNames.Add($f) }
    }

    $includedFiles = [System.Collections.Generic.List[object]]::new()
    $skippedLarge = [System.Collections.Generic.List[string]]::new()

    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push($root)
    $rootNormalized = $root.TrimEnd('\')

    while ($stack.Count -gt 0) {
        $currentDir = $stack.Pop()
        $entries = $null
        try {
            $entries = [System.IO.Directory]::EnumerateFileSystemEntries($currentDir)
        } catch {
            continue
        }

        foreach ($entry in $entries) {
            $relPath = $entry.Substring($rootNormalized.Length).TrimStart('\')
            $leaf = [System.IO.Path]::GetFileName($entry)

            if ([System.IO.Directory]::Exists($entry)) {
                if (([System.IO.File]::GetAttributes($entry) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                if ($excludeDirNames.Contains($leaf)) { continue }
                $skipPrefix = $false
                foreach ($pref in $excludeRelPrefixes) {
                    if ($relPath.Equals($pref, [System.StringComparison]::OrdinalIgnoreCase) -or
                        $relPath.StartsWith("$pref\", [System.StringComparison]::OrdinalIgnoreCase)) {
                        $skipPrefix = $true
                        break
                    }
                }
                if (-not $skipPrefix) {
                    $stack.Push($entry)
                }
            } else {
                if ($excludeFileNames.Contains($leaf)) { continue }
                $ext = [System.IO.Path]::GetExtension($leaf)
                if (-not $allowedExts.Contains($ext)) { continue }

                $fi = [System.IO.FileInfo]::new($entry)
                if ($fi.Length -gt $MaxFileBytes) {
                    $skippedLarge.Add("$relPath ($([Math]::Round($fi.Length / 1KB, 1)) KB)")
                    continue
                }

                $includedFiles.Add([PSCustomObject]@{
                    FullName = $entry
                    RelPath  = $relPath.Replace('\', '/')
                    Size     = $fi.Length
                })
            }
        }
    }

    $sortedFiles = $includedFiles | Sort-Object RelPath
    Write-Host "[$name] Ditemukan $($sortedFiles.Count) file sumber, mengemas ke $TargetSnapshotDir ..." -ForegroundColor DarkGray

    if (-not (Test-Path -LiteralPath $TargetSnapshotDir)) {
        New-Item -ItemType Directory -Path $TargetSnapshotDir -Force | Out-Null
    }

    # Bersihkan file snapshot lama
    Get-ChildItem -LiteralPath $TargetSnapshotDir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(00_manifest_and_git\.md|\d{2}_codebase_part\d+\.txt)$' } |
        Remove-Item -Force -ErrorAction SilentlyContinue

    # Tulis chunk codebase
    $chunkIndex = 1
    $sb = [System.Text.StringBuilder]::new()
    $currentBytes = 0
    $chunkFiles = [System.Collections.Generic.List[string]]::new()

    $flushChunk = {
        param([int]$idx, [System.Text.StringBuilder]$builder)
        $fileName = ('{0:D2}_codebase_part{1}.txt' -f $idx, $idx)
        $outPath = Join-Path $TargetSnapshotDir $fileName
        [System.IO.File]::WriteAllText($outPath, $builder.ToString(), [System.Text.UTF8Encoding]::new($false))
        $chunkFiles.Add($fileName)
    }

    foreach ($f in $sortedFiles) {
        if (Test-IsBinaryFile -FilePath $f.FullName) { continue }
        $content = ''
        try {
            $content = [System.IO.File]::ReadAllText($f.FullName)
        } catch {
            continue
        }
        if ($content.IndexOf([char]0) -ge 0) { continue }
        $block = "===== FILE: $($f.RelPath) ($($f.Size) B) =====`n$content`n`n"
        $blockBytes = [System.Text.Encoding]::UTF8.GetByteCount($block)

        if ($currentBytes -gt 0 -and ($currentBytes + $blockBytes) -gt $MaxChunkBytes) {
            & $flushChunk $chunkIndex $sb
            $chunkIndex++
            $null = $sb.Clear()
            $currentBytes = 0
        }
        $null = $sb.Append($block)
        $currentBytes += $blockBytes
    }

    if ($sb.Length -gt 0) {
        & $flushChunk $chunkIndex $sb
    }

    # Tulis manifest & git info
    $timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    $gitSummary = Get-GitSummary -RepoPath $root
    $extraGit = ''
    if ($Config.ContainsKey('SubRepos')) {
        foreach ($sub in $Config.SubRepos) {
            $subPath = Join-Path $root $sub
            if (Test-Path -LiteralPath $subPath) {
                $extraGit += "`n## Sub-Repo: $sub`n" + (Get-GitSummary -RepoPath $subPath) + "`n"
            }
        }
    }

    $fileListLines = ($sortedFiles | ForEach-Object { "- $($_.RelPath) ($($_.Size) B)" }) -join "`n"
    $skippedLines = if ($skippedLarge.Count -gt 0) { ($skippedLarge | ForEach-Object { "- $_" }) -join "`n" } else { "(tidak ada)" }
    $chunkList = ($chunkFiles | ForEach-Object { "- $_" }) -join "`n"

    $manifest = @"
# AirLock Audit Snapshot: @$name

- **Synced At:** $timestamp
- **Local Root:** $root
- **Total Files Included:** $($sortedFiles.Count)
- **Snapshot Chunks:**
$chunkList

## Git Overview
$gitSummary
$extraGit

## Skipped Files (>$($MaxFileBytes / 1KB) KB)
$skippedLines

## Included File Tree
$fileListLines
"@

    $manifestPath = Join-Path $TargetSnapshotDir '00_manifest_and_git.md'
    [System.IO.File]::WriteAllText($manifestPath, $manifest, [System.Text.UTF8Encoding]::new($false))

    Write-Host "[$name] Selesai: $($sortedFiles.Count) file dikemas menjadi $($chunkFiles.Count) chunk -> $TargetSnapshotDir" -ForegroundColor Green
}

# Konfigurasi 3 workspace aktif AirLock
$workspaceConfigs = @(
    @{
        Name               = 'tauri-mcp-hub'
        RootPath           = 'D:\tauri-mcp-hub'
        Extensions         = @('.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs', '.rs', '.toml', '.json', '.html', '.css', '.md', '.ps1', '.yml', '.yaml', '.sh')
        ExcludeDirNames    = @('.git', 'node_modules', 'target', 'dist', 'build', '.airlock', 'icons')
        ExcludeRelPrefixes = @('src-tauri\gen')
        ExcludeFileNames   = @('package-lock.json', 'Cargo.lock')
    },
    @{
        Name               = 'cs16'
        RootPath           = 'D:\cs16'
        Extensions         = @('.c', '.cpp', '.h', '.hpp', '.sma', '.inc', '.inl', '.cfg', '.ini', '.rc', '.py', '.ps1', '.bat', '.sh', '.cmake', '.txt', '.md', '.json', '.yml', '.yaml', '.html', '.css', '.js', '.ts', '.scr')
        ExcludeDirNames    = @('.git', '.venv', 'venv', 'site-packages', '.studio_logs', '.studio_glove_presets', 'backups', 'backup', 'cache', 'skins', 'cs16-skins&misc', '_archive_amxx', '_archive_client_dll', '_backup_goldsrc_binaries', 'staging', '3rdparty', 'htmlcache', '.fontcache', 'cstrike_downloads', 'cstrike_hd', 'maps', 'models', 'sound', 'sprites', 'gfx', 'overviews', 'media', 'logos', 'save', 'logs', 'valve', 'xash3d', 'platform', 'android', 'build', 'out', '.airlock', '__pycache__', 'node_modules')
        ExcludeRelPrefixes = @(
            'cs16-game\localization',
            'cs16-game\cstrike\classes',
            'cs16-game\cstrike\cl_dlls',
            'cs16-game\cstrike\dlls',
            'cs16-game\cstrike\events',
            'cs16-game\cstrike\manual',
            'cs16-game\cstrike\materials',
            'cs16-game\cstrike\resource',
            'cs16-game\cstrike\addons\metamod',
            'cs16-game\cstrike\addons\podbot',
            'cs16-game\cstrike\addons\yapb',
            'cs16-game\cstrike\addons\amxmodx\data',
            'cs16-game\cstrike\addons\amxmodx\dlls',
            'cs16-game\cstrike\addons\amxmodx\modules',
            'cs16-game\cstrike\addons\amxmodx\plugins',
            'cs16-emptyx-customization\.agents',
            'cs16-emptyx-customization\.studio_glove_presets',
            'cs16-emptyx-customization\.studio_profiles',
            'cs16-emptyx-customization\.studio_thumb_cache',
            'cs16-emptyx-customization\assets',
            'cs16-emptyx-customization\cstrike',
            'cs16-emptyx-customization\my_mods',
            'cs16-emptyx-customization\scratch',
            'cs16-emptyx-customization\tools\llvm-mingw-20261006-msvcrt-x86_64'
        )
        ExcludeFileNames   = @('console_history.txt', 'readme.txt')
        SubRepos           = @('cs16-client')
    },
    @{
        Name               = 'powershell'
        RootPath           = 'C:\Users\EmptyX\Documents\PowerShell'
        Extensions         = @('.ps1', '.psm1', '.psd1', '.toml', '.json', '.md', '.yml', '.yaml', '.py', '.sh', '.txt')
        ExcludeDirNames    = @('.git', 'Help', '.airlock', '.emptyx', 'artifacts', '.venv', 'venv', 'site-packages', '__pycache__', 'node_modules')
        ExcludeRelPrefixes = @(
            'Modules\Pester',
            'Modules\PSFzf',
            'Modules\PSReadLine',
            'Modules\PSScriptAnalyzer',
            'Modules\Terminal-Icons',
            'Modules\ZLocation',
            'Scripts\InstalledScriptInfos'
        )
        ExcludeFileNames   = @()
    }
)

$maxFileBytes = $MaxFileSizeKB * 1024
$maxChunkBytes = $MaxChunkSizeKB * 1024

if ($DryRun) {
    $auditRoot = Join-Path $env:TEMP 'AirLock-AutoAudit-DryRun'
    Write-Host "[DryRun] Output diarahkan ke: $auditRoot" -ForegroundColor Magenta
} else {
    $auditRoot = Start-GoogleDriveIfNeeded
}

$selectedWorkspaces = @($Workspaces | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

foreach ($ws in $workspaceConfigs) {
    if ($selectedWorkspaces -notcontains $ws.Name) { continue }
    $targetDir = Join-Path (Join-Path $auditRoot $ws.Name) '_snapshot'
    Export-WorkspaceSnapshot -Config $ws -TargetSnapshotDir $targetDir -MaxFileBytes $maxFileBytes -MaxChunkBytes $maxChunkBytes
}

Write-Host "`nSemua snapshot workspace berhasil diperbarui di: $auditRoot" -ForegroundColor Cyan

if ($CloseDriveAfter -and -not $DryRun) {
    Write-Host "[Drive] Menunggu 15 detik agar Google Drive selesai mengunggah..." -ForegroundColor Cyan
    Start-Sleep -Seconds 15
    Get-Process -Name 'GoogleDriveFS' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Host "[Drive] Google Drive for Desktop ditutup." -ForegroundColor Yellow
}
