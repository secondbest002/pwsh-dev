<#
.SYNOPSIS
    Sleep Timer for Windows: Closes active applications gracefully and shuts down the laptop.

.DESCRIPTION
    Designed for users who fall asleep while watching YouTube or media at night.
    Runs as a background worker so the user can close the terminal.
    Sends CloseMainWindow() to all user applications so browsers and media players save
    their session cleanly, waits briefly, and then powers off the laptop.

.PARAMETER Duration
    The duration before shutdown (e.g. 30, 45, '1h', '30m', '1.5h', 60).

.PARAMETER Action
    The power action to perform. Valid values: Shutdown (default), Hibernate, Sleep.

.PARAMETER Foreground
    If specified, runs the countdown interactively in the current console instead of background.

.PARAMETER Cancel
    Cancels any active sleep timer. Equivalent to Stop-SleepTimer.

.PARAMETER Status
    Shows the current sleep timer status. Equivalent to Get-SleepTimer.

.PARAMETER Force
    Skips interactive confirmation when cancelling or resetting an existing timer.

.EXAMPLE
    Start-SleepTimer 30
    Starts a 30-minute sleep timer.

.EXAMPLE
    sleeptimer 1h
    Starts a 1-hour sleep timer.

.EXAMPLE
    sleeptimer
    Opens the interactive preset menu.

.EXAMPLE
    cancelsleep
    Cancels any active sleep timer.
#>

function ConvertTo-SleepDurationMinutes {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$InputString
    )

    $clean = $InputString.Trim().ToLower()

    # Plain number (e.g. "30", "45.5")
    if ($clean -match '^\d+(\.\d+)?$') {
        return [double]$clean
    }

    # Hours (e.g. "1h", "1.5h", "2hours")
    if ($clean -match '^(\d+(\.\d+)?)\s*h(our(s)?)?$') {
        return [double]$matches[1] * 60
    }

    # Minutes (e.g. "30m", "45min", "90mins", "15minutes")
    if ($clean -match '^(\d+(\.\d+)?)\s*m(in(ute)?s?)?$') {
        return [double]$matches[1]
    }

    # Seconds (e.g. "120s")
    if ($clean -match '^(\d+(\.\d+)?)\s*s(ec(ond(s)?)?)?$') {
        return [double]$matches[1] / 60
    }

    return $null
}

function Get-SleepTimerStatePath {
    $configDir = if (Get-Command Get-EXDataRoot -ErrorAction SilentlyContinue) {
        Get-EXDataRoot
    }
    else {
        Join-Path $HOME '.config\emptyx'
    }
    if (-not (Test-Path -LiteralPath $configDir)) {
        $null = New-Item -ItemType Directory -Path $configDir -Force
    }
    return (Join-Path $configDir 'sleeptimer.json')
}

function Test-SleepTimerWorkerAlive {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        $State
    )

    if (-not $State -or -not $State.PID) {
        return $false
    }

    $proc = Get-Process -Id $State.PID -ErrorAction SilentlyContinue
    if (-not $proc) {
        return $false
    }

    if ($proc.ProcessName -notin @('pwsh', 'powershell')) {
        return $false
    }

    if ($State.PSObject.Properties['ProcessName'] -and $State.ProcessName) {
        if ($proc.ProcessName -ne $State.ProcessName) {
            return $false
        }
    }

    if ($State.PSObject.Properties['ProcessStartTimeUtc'] -and $State.ProcessStartTimeUtc) {
        try {
            $recordedUtc = [DateTime]::Parse($State.ProcessStartTimeUtc).ToUniversalTime()
            $actualUtc = $proc.StartTime.ToUniversalTime()
            if ([Math]::Abs(($actualUtc - $recordedUtc).TotalSeconds) -ge 5) {
                return $false
            }
        }
        catch {
            return $false
        }
    }

    return $true
}

function Get-SleepTimer {
    <#
    .SYNOPSIS
        Gets the status of the currently active sleep timer.
    #>
    [CmdletBinding()]
    param()

    $statePath = Get-SleepTimerStatePath

    if (-not (Test-Path -LiteralPath $statePath)) {
        return $null
    }

    try {
        $json = Get-Content -LiteralPath $statePath -Raw -ErrorAction Stop
        $state = $json | ConvertFrom-Json

        # Verify worker process identity is still alive
        if (-not (Test-SleepTimerWorkerAlive -State $state)) {
            Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
            return $null
        }

        $endTime = [DateTime]::Parse($state.EndTime)
        $remaining = $endTime - (Get-Date)

        if ($remaining.TotalSeconds -le 0) {
            return $null
        }

        return [PSCustomObject]@{
            Active          = $true
            PID             = $state.PID
            StartTime       = [DateTime]::Parse($state.StartTime)
            EndTime         = $endTime
            DurationMinutes = $state.DurationMinutes
            Action          = $state.Action
            Remaining       = $remaining
            RemainingText   = "{0}m {1}s" -f [Math]::Floor($remaining.TotalMinutes), $remaining.Seconds
        }
    }
    catch {
        return $null
    }
}

function Stop-SleepTimer {
    <#
    .SYNOPSIS
        Cancels any active sleep timer.
    .ALIAS
        cancelsleep
    #>
    [CmdletBinding()]
    param(
        [switch]$Quiet
    )

    $statePath = Get-SleepTimerStatePath
    $cancelled = $false

    if (Test-Path -LiteralPath $statePath) {
        try {
            $json = Get-Content -LiteralPath $statePath -Raw -ErrorAction SilentlyContinue
            $state = $json | ConvertFrom-Json
            if (Test-SleepTimerWorkerAlive -State $state) {
                Stop-Process -Id $state.PID -Force -ErrorAction SilentlyContinue
                $cancelled = $true
            }
        }
        catch {
            Write-Verbose "Stop-SleepTimer state inspection error: $_"
        }

        Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
        $cancelled = $true
    }

    # Cancel any native Windows shutdown timer just in case
    try {
        & shutdown.exe /a 2>$null
    }
    catch { }

    if (-not $Quiet) {
        $icon = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Success" } else { "[OK]" }
        if ($cancelled) {
            Write-Host "`n $icon Sleep Timer berhasil dibatalkan. Laptop tidak akan dimatikan.`n" -ForegroundColor Green
        }
        else {
            Write-Host "`n Tidak ada Sleep Timer yang sedang aktif.`n" -ForegroundColor DarkGray
        }
    }
}

function Invoke-EXGracefulWindowClose {
    <#
    .SYNOPSIS
        Closes all visible user applications gracefully before shutdown.
    #>
    [CmdletBinding()]
    param(
        [int]$WaitSeconds = 4
    )

    $exclude = @(
        'explorer', 'dwm', 'Taskmgr', 'ShellExperienceHost',
        'StartMenuExperienceHost', 'SearchHost', 'ApplicationFrameHost',
        'SystemSettings', 'pwsh', 'powershell', 'cmd', 'conhost', 'WindowsTerminal'
    )

    $targetProcs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.MainWindowHandle -ne 0 -and
        $_.Id -ne $PID -and
        $_.ProcessName -notin $exclude
    }

    foreach ($proc in $targetProcs) {
        try {
            $null = $proc.CloseMainWindow()
        }
        catch { }
    }

    Start-Sleep -Seconds $WaitSeconds
}

function Start-SleepTimer {
    <#
    .SYNOPSIS
        Starts a Sleep Timer to close applications and power off the laptop.
    .ALIAS
        sleeptimer, sleep-timer
    #>
    [CmdletBinding(DefaultParameterSetName = 'Start')]
    param(
        [Parameter(Position = 0, ParameterSetName = 'Start')]
        [string]$Duration,

        [Parameter(ParameterSetName = 'Start')]
        [ValidateSet('Shutdown', 'Hibernate', 'Sleep')]
        [string]$Action = 'Shutdown',

        [Parameter(ParameterSetName = 'Start')]
        [switch]$Foreground,

        [Parameter(ParameterSetName = 'Start')]
        [switch]$Force,

        [Parameter(ParameterSetName = 'Cancel')]
        [switch]$Cancel,

        [Parameter(ParameterSetName = 'Status')]
        [switch]$Status
    )

    # Handle -Cancel switch
    if ($Cancel) {
        Stop-SleepTimer
        return
    }

    # Handle -Status switch
    if ($Status) {
        $current = Get-SleepTimer
        if ($current) {
            $iconClock = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Uptime" } else { "[T]" }
            Write-Host "`n $iconClock Sleep Timer Aktif" -ForegroundColor Cyan
            Write-Host " ────────────────────────────────────────" -ForegroundColor DarkGray
            Write-Host " Sisa Waktu : $($current.RemainingText)" -ForegroundColor Yellow
            Write-Host " Jadwal     : $($current.EndTime.ToString('HH:mm:ss'))" -ForegroundColor Gray
            Write-Host " Aksi       : $($current.Action)" -ForegroundColor Gray
            Write-Host " Batalkan   : ketik 'cancelsleep'`n" -ForegroundColor DarkGray
        }
        else {
            Write-Host "`n Tidak ada Sleep Timer yang sedang aktif.`n" -ForegroundColor DarkGray
        }
        return
    }

    # Check for already active sleep timer
    $existing = Get-SleepTimer
    if ($existing -and -not $Force) {
        $iconWarn = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Warning" } else { "[!]" }
        Write-Host "`n $iconWarn Sleep Timer saat ini SEDANG AKTIF!" -ForegroundColor Yellow
        Write-Host " Sisa Waktu : $($existing.RemainingText) (Jadwal: $($existing.EndTime.ToString('HH:mm:ss')))" -ForegroundColor Gray
        Write-Host " Aksi       : $($existing.Action)`n" -ForegroundColor Gray

        Write-Host " [1] Batalkan Sleep Timer sekarang" -ForegroundColor Red
        Write-Host " [2] Setel ulang timer baru" -ForegroundColor Cyan
        Write-Host " [0] Biarkan tetap berjalan (Keluar)`n" -ForegroundColor DarkGray

        $choice = Read-Host " Masukkan pilihan [0-2]"
        switch ($choice) {
            '1' {
                Stop-SleepTimer
                return
            }
            '2' {
                Stop-SleepTimer -Quiet
                # Proceed with new timer
            }
            default {
                Write-Host " Sleep Timer tetap berjalan di latar belakang.`n" -ForegroundColor Gray
                return
            }
        }
    }
    elseif ($existing -and $Force) {
        Stop-SleepTimer -Quiet
    }

    # If duration was not provided, show interactive selection menu
    if (-not $Duration) {
        $iconClock = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Uptime" } else { "[T]" }
        Write-Host ""
        Write-Host " ╔══════════════════════════════════════════════════════╗" -ForegroundColor Cyan
        Write-Host " ║              EMPTYX SLEEP TIMER                      ║" -ForegroundColor Cyan
        Write-Host " ║  Otomatis tutup semua aplikasi & shutdown laptop     ║" -ForegroundColor DarkCyan
        Write-Host " ╚══════════════════════════════════════════════════════╝" -ForegroundColor Cyan
        Write-Host ""
        Write-Host " Pilih durasi sebelum laptop dimatikan:" -ForegroundColor White
        Write-Host "   [1] 15 Menit" -ForegroundColor Gray
        Write-Host "   [2] 30 Menit  (Rekomendasi Nonton)" -ForegroundColor Yellow
        Write-Host "   [3] 45 Menit" -ForegroundColor Gray
        Write-Host "   [4] 60 Menit  (1 Jam)" -ForegroundColor Gray
        Write-Host "   [5] 90 Menit  (1.5 Jam)" -ForegroundColor Gray
        Write-Host "   [6] 120 Menit (2 Jam)" -ForegroundColor Gray
        Write-Host "   [7] Custom durasi (menit)" -ForegroundColor Cyan
        Write-Host "   [0] Batal / Keluar" -ForegroundColor DarkGray
        Write-Host ""

        $menuChoice = Read-Host " Masukkan pilihan [0-7]"
        switch ($menuChoice) {
            '1' { $Duration = '15m' }
            '2' { $Duration = '30m' }
            '3' { $Duration = '45m' }
            '4' { $Duration = '60m' }
            '5' { $Duration = '90m' }
            '6' { $Duration = '120m' }
            '7' {
                $customInput = Read-Host " Masukkan durasi dalam menit (misal 35)"
                $Duration = $customInput
            }
            default {
                Write-Host " Dibatalkan.`n" -ForegroundColor DarkGray
                return
            }
        }
    }

    $minutes = ConvertTo-SleepDurationMinutes -InputString $Duration
    if (-not $minutes -or $minutes -le 0) {
        $iconErr = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Error" } else { "[x]" }
        Write-Host "`n $iconErr Format durasi tidak valid: '$Duration'. Contoh: 30, 45m, 1h, 1.5h`n" -ForegroundColor Red
        return
    }

    $statePath = Get-SleepTimerStatePath
    $targetTime = (Get-Date).AddMinutes($minutes)

    if ($Foreground) {
        # Foreground countdown loop
        $iconClock = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Uptime" } else { "[T]" }
        Write-Host "`n $iconClock Sleep Timer dimulai: $minutes menit" -ForegroundColor Cyan
        Write-Host " Laptop akan melakukan $Action pada pukul $($targetTime.ToString('HH:mm:ss'))." -ForegroundColor Gray
        Write-Host " Tekan Ctrl+C untuk membatalkan kapan saja.`n" -ForegroundColor DarkGray

        try {
            while ((Get-Date) -lt $targetTime) {
                $rem = $targetTime - (Get-Date)
                $remText = "{0:D2}:{1:D2}:{2:D2}" -f [int]$rem.TotalHours, $rem.Minutes, $rem.Seconds
                Write-Host -NoNewline "`r Sisa waktu: $remText (Target: $($targetTime.ToString('HH:mm:ss'))) "
                Start-Sleep -Seconds 1
            }
            Write-Host "`n`n Waktu habis! Menutup semua jendela aplikasi..." -ForegroundColor Yellow
            Invoke-EXGracefulWindowClose -WaitSeconds 4

            if ($Action -eq 'Hibernate') {
                & shutdown.exe /h
            }
            elseif ($Action -eq 'Sleep') {
                Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
                [System.Windows.Forms.Application]::SetSuspendState([System.Windows.Forms.PowerState]::Suspend, $false, $false)
            }
            else {
                try { Stop-Computer -Force -ErrorAction Stop } catch { & shutdown.exe /s /t 0 /f }
            }
        }
        finally {
            Remove-Item -Path $statePath -Force -ErrorAction SilentlyContinue
        }
        return
    }

    # Background worker mode
    $timerId = [guid]::NewGuid().ToString('N')

    # Construct script for background worker (parent owns state file creation)
    $workerScript = @"
`$ErrorActionPreference = 'SilentlyContinue'
`$minutes = $minutes
`$action = '$Action'
`$timerId = '$timerId'
`$stateFile = '$($statePath.Replace("'", "''"))'
`$targetTime = (Get-Date).AddMinutes(`$minutes)

# Startup grace wait (up to 3s) for parent to write sleeptimer.json with matching TimerId
`$ready = `$false
for (`$i = 0; `$i -lt 30; `$i++) {
    if (Test-Path -LiteralPath `$stateFile) {
        try {
            `$st = Get-Content -LiteralPath `$stateFile -Raw | ConvertFrom-Json
            if (`$st.TimerId -eq `$timerId) {
                `$ready = `$true
                break
            }
        } catch { }
    }
    Start-Sleep -Milliseconds 100
}
if (-not `$ready) { exit }

`$beeped = `$false
while ((Get-Date) -lt `$targetTime) {
    if (-not (Test-Path -LiteralPath `$stateFile)) { exit }
    try {
        `$cur = Get-Content -LiteralPath `$stateFile -Raw | ConvertFrom-Json
        if (`$cur.TimerId -ne `$timerId) { exit }
    } catch { exit }

    `$diff = (`$targetTime - (Get-Date)).TotalSeconds
    if (`$diff -le 60 -and -not `$beeped) {
        `$beeped = `$true
        try { [System.Console]::Beep(800, 350) } catch { }
    }

    Start-Sleep -Seconds 1
}

# Close active windows gracefully
`$exclude = @(
    'explorer', 'dwm', 'Taskmgr', 'ShellExperienceHost',
    'StartMenuExperienceHost', 'SearchHost', 'ApplicationFrameHost',
    'SystemSettings', 'pwsh', 'powershell', 'cmd', 'conhost', 'WindowsTerminal'
)

`$targetProcs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
    `$_.MainWindowHandle -ne 0 -and
    `$_.Id -ne `$PID -and
    `$_.ProcessName -notin `$exclude
}

foreach (`$proc in `$targetProcs) {
    try { `$null = `$proc.CloseMainWindow() } catch { }
}

Start-Sleep -Seconds 4

# Clean up state file
if (Test-Path -LiteralPath `$stateFile) {
    Remove-Item -LiteralPath `$stateFile -Force -ErrorAction SilentlyContinue
}

# Execute power action
if (`$action -eq 'Hibernate') {
    & shutdown.exe /h
}
elseif (`$action -eq 'Sleep') {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    [System.Windows.Forms.Application]::SetSuspendState([System.Windows.Forms.PowerState]::Suspend, `$false, `$false)
}
else {
    try { Stop-Computer -Force -ErrorAction Stop } catch { & shutdown.exe /s /t 0 /f }
}
"@

    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($workerScript))

    # Detect pwsh or powershell executable
    $psExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }

    $proc = Start-Process -FilePath $psExe -ArgumentList '-NoProfile', '-WindowStyle', 'Hidden', '-EncodedCommand', $encoded -PassThru

    # Parent writes authoritative state with full process identity
    $procStartUtc = try { $proc.StartTime.ToUniversalTime().ToString('o') } catch { (Get-Date).ToUniversalTime().ToString('o') }
    $immediateState = @{
        PID                 = $proc.Id
        TimerId             = $timerId
        ProcessName         = $proc.ProcessName
        ProcessStartTimeUtc = $procStartUtc
        StartTime           = (Get-Date).ToString('o')
        EndTime             = $targetTime.ToString('o')
        DurationMinutes     = $minutes
        Action              = $Action
        Status              = 'Running'
    }
    $immediateState | ConvertTo-Json | Set-Content -LiteralPath $statePath -Force

    $iconClock = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Uptime" } else { "[T]" }
    $iconSuccess = if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) { Get-EXGlyph "Success" } else { "[OK]" }

    Write-Host ""
    Write-Host " $iconSuccess Sleep Timer Aktif!" -ForegroundColor Green
    Write-Host " ──────────────────────────────────────────────────────────" -ForegroundColor DarkGray
    Write-Host " Durasi     : $minutes menit" -ForegroundColor White
    Write-Host " Jadwal     : $($targetTime.ToString('HH:mm:ss'))" -ForegroundColor Yellow
    Write-Host " Aksi       : $Action (Tutup aplikasi & matikan laptop)" -ForegroundColor Gray
    Write-Host " Background : Berjalan di latar belakang (terminal aman ditutup)" -ForegroundColor DarkCyan
    Write-Host " Pembatalan : Ketik 'cancelsleep' kapan saja untuk membatalkan" -ForegroundColor Magenta
    Write-Host " ──────────────────────────────────────────────────────────`n" -ForegroundColor DarkGray
}
