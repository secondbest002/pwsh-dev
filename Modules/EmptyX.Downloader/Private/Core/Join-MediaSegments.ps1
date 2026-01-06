function Join-MediaSegments {
    <#
    .SYNOPSIS
    Joins multiple video segments into a single file using FFmpeg.
    
    .DESCRIPTION
    Uses the FFmpeg 'concat demuxer' to efficiently merge video clips without re-encoding.
    Ideal for joining Instagram Stories or multi-part TikToks.
    
    .PARAMETER Segments
    List of file paths to join. Must be sorted in desired order.
    
    .PARAMETER OutputPath
    Path for the final joined video.
    
    .PARAMETER Cleanup
    If set, moves original segments to Recycle Bin after successful join.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [string[]]$Segments,
        
        [Parameter(Mandatory)]
        [string]$OutputPath,
        
        [switch]$Cleanup
    )
    
    # 1. Validation
    if ($Segments.Count -lt 2) {
        Write-Verbose "[Stitcher] Not enough segments to join ($($Segments.Count)). Skipping."
        return $null
    }
    
    # Check FFmpeg
    if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
        Write-Warning "[Stitcher] FFmpeg not found. Cannot join segments."
        return $null
    }
    
    $SanitizedSegments = @()
    foreach ($S in $Segments) {
        if (Test-Path $S) { $SanitizedSegments += $S }
    }
    
    if ($SanitizedSegments.Count -eq 0) { return $null }
    
    # 2. Create Concat List (mylist.txt)
    # Format: file '/path/to/file.mp4'
    $TempList = [System.IO.Path]::GetTempFileName()
    $ListContent = @()
    
    foreach ($File in $SanitizedSegments) {
        # Escape single quotes for ffmpeg
        $EscapedPath = $File -replace "'", "'\''" 
        $ListContent += "file '$EscapedPath'"
    }
    
    $ListContent | Set-Content -Path $TempList -Encoding UTF8
    
    Write-SereneLog -Message "Stitching $($SanitizedSegments.Count) segments..." -Style Info -Icon "🧵"
    
    # 3. Execute FFmpeg
    # -f concat: Use concat demuxer
    # -safe 0: Allow absolute paths
    # -c copy: Stream copy (no re-encoding, extremely fast)
    $ProcessArgs = @(
        "-f", "concat",
        "-safe", "0",
        "-i", $TempList,
        "-c", "copy",
        "-y", # Overwrite output
        $OutputPath
    )
    
    $Result = Start-Process -FilePath "ffmpeg" -ArgumentList $ProcessArgs -NoNewWindow -PassThru -Wait
    
    Remove-Item $TempList -Force -ErrorAction SilentlyContinue
    
    if ($Result.ExitCode -eq 0) {
        Write-SereneLog -Message "Stitch Complete: $(Split-Path $OutputPath -Leaf)" -Style Success -Icon "✅"
        
        # 4. Cleanup (Optional)
        if ($Cleanup) {
            foreach ($File in $SanitizedSegments) {
                # Use Remove-ToRecycleBin if available (from Core), else Move to a .spliced folder?
                # For safety, let's look for Remove-ToRecycleBin
                if (Get-Command Remove-ToRecycleBin -ErrorAction SilentlyContinue) {
                    Remove-ToRecycleBin -Path $File
                }
                else {
                    Rename-Item -Path $File -NewName "$($File).stitched"
                }
            }
        }
        return $OutputPath
    }
    else {
        Write-SereneLog -Message "Stitch Failed (Exit Code: $($Result.ExitCode))" -Style Error -Icon "❌"
        return $null
    }
}
