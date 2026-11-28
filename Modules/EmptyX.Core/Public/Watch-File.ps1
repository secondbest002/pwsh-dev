function Watch-File {
    <#
    .SYNOPSIS
    Plays a media file using VLC or the system default media player.
    .DESCRIPTION
    Resolves the target path (supporting hidden files) and plays it.
    Uses structured logging (Write-EXLog).
    .PARAMETER Path
    The path of the media file to play.
    .EXAMPLE
    Watch-File -Path "secret_movie.mp4"
    .EXAMPLE
    watch secret_movie.mp4
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [string]$Path
    )

    process {
        $item = $null
        try {
            # Use Get-Item -Force to resolve hidden files
            $item = Get-Item -Path $Path -Force -ErrorAction Stop
        }
        catch {
            Write-EXLog -Message "Failed to resolve media path '$Path': $($_.Exception.Message)" -Level Warn -Source "EmptyX.Core"
            return
        }

        $absolutePath = $item.FullName

        if (-not (Test-Path -LiteralPath $absolutePath -Force)) {
            Write-EXLog -Message "Media path does not exist: '$absolutePath'" -Level Warn -Source "EmptyX.Core"
            return
        }

        # Locate VLC
        $vlcPath = $null
        $standardPaths = @(
            "C:\Program Files\VideoLAN\VLC\vlc.exe",
            "C:\Program Files (x86)\VideoLAN\VLC\vlc.exe"
        )

        foreach ($p in $standardPaths) {
            if (Test-Path $p) {
                $vlcPath = $p
                break
            }
        }

        if (-not $vlcPath) {
            $cmd = Get-Command vlc -ErrorAction SilentlyContinue
            if ($cmd) {
                $vlcPath = $cmd.Source
            }
        }

        try {
            if ($vlcPath) {
                Write-EXLog -Message "Playing '$absolutePath' in VLC..." -Level Info -Source "EmptyX.Core"
                # Start VLC with path quoted to prevent space splitting
                Start-Process -FilePath $vlcPath -ArgumentList "`"$absolutePath`""
            }
            else {
                Write-EXLog -Message "VLC not found. Launching system default media player for '$absolutePath'..." -Level Info -Source "EmptyX.Core"
                Start-Process -FilePath $absolutePath
            }
        }
        catch {
            Write-EXLog -Message "Failed to play media '$absolutePath': $($_.Exception.Message)" -Level Error -Source "EmptyX.Core"
        }
    }
}
