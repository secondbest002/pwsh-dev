function Start-DownloaderDaemon {
    <#
    .SYNOPSIS
    Starts the "Passive Fisher" background watcher.
    #>
    [CmdletBinding()]
    [Alias("Watch-Downloads")]
    param(
        [string]$InputFile,
        [int]$Interval = 10
    )
    
    if (-not $InputFile) {
        $InputFile = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Downloads\EmptyX_ToDownload.txt"
    }
    
    if (-not (Test-Path $InputFile)) {
        New-Item -Path $InputFile -ItemType File -Force | Out-Null
    }
    
    Clear-Host
    Write-SereneHeader -Title "Passive Fisher" -Subtitle "Watching: $(Split-Path $InputFile -Leaf)" -Icon "🎣" -Style "cyan"
    
    while ($true) {
        try {
            if ((Get-Item $InputFile).Length -gt 0) {
                $Lines = Get-Content $InputFile -ErrorAction SilentlyContinue
                if ($Lines) {
                    Clear-Content $InputFile -ErrorAction SilentlyContinue 
                    foreach ($Line in $Lines) {
                        if (-not [string]::IsNullOrWhiteSpace($Line)) {
                            Invoke-SmartDownload -InputStr $Line.Trim()
                        }
                    }
                }
            }
        }
        catch {
            Write-SereneLog -Message "Daemon Error: $_" -Style Error
        }
        Start-Sleep -Seconds $Interval
    }
}

function Invoke-SmartDownload {
    param([string]$InputStr)
    
    Write-SereneLog -Message "Catch: $InputStr" -Style Info -Icon "🎣"
    
    if ($InputStr -match "youtube\.com|youtu\.be") {
        Get-YouTube -Url $InputStr -Confirm:$false
        return
    }
    if ($InputStr -match "instagram\.com") {
        Get-Instagram -Target $InputStr -PassThru
        return
    }
    if ($InputStr -match "tiktok\.com") {
        Get-TikTok -Username $InputStr
        return
    }
    
    Write-SereneLog -Message "Probing Username: $InputStr" -Style Muted -Icon "🔎"
    
    $IGSim = Start-Process gallery-dl -ArgumentList "--simulate", "https://www.instagram.com/$InputStr/" -NoNewWindow -Wait -PassThru
    $IGExit = if ($IGSim) { $IGSim.ExitCode } else { -1 }
    
    if ($IGExit -eq 0) {
        Write-SereneLog -Message "Identified as Instagram Profile" -Style Success
        Get-Instagram -Target $InputStr
        return
    }
    
    $TTSim = Start-Process gallery-dl -ArgumentList "--simulate", "https://www.tiktok.com/@$InputStr" -NoNewWindow -Wait -PassThru
    $TTExit = if ($TTSim) { $TTSim.ExitCode } else { -1 }
    
    if ($TTExit -eq 0) {
        Write-SereneLog -Message "Identified as TikTok Profile" -Style Success
        Get-TikTok -Username $InputStr
        return
    }
    
    Write-SereneLog -Message "Could not identify platform for: $InputStr" -Style Warning
}
