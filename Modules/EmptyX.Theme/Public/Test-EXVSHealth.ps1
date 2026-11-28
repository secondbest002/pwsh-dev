function Test-EXVSHealth {
    <#
    .SYNOPSIS
    Diagnoses environment health for EXVS.
    
    .DESCRIPTION
    Checks if Python is available, if the 'rich' library is installed,
    and if NerdFonts are potentially supported. Returns a health report object.
    
    .EXAMPLE
    Test-EXVSHealth
    
    .EXAMPLE
    Test-EXVSHealth -Fix
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [switch]$Fix
    )
    
    Write-SereneLog -Message "Diagnosing EXVS Environment..." -Style "Info"
    
    $Report = [ordered]@{
        Python      = $false
        Rich        = $false
        ExvsScript  = $false
        Glyphs      = $false
        Status      = "Critical"
    }
    
    # 1. Check Python
    if (Get-Command python -ErrorAction SilentlyContinue) {
        $Report.Python = $true
        Write-SereneLog -Message "Python found." -Style "Success" -Indent 1
        
        # 2. Check Rich
        try {
            $null = python -c "import rich" 2>&1
            if ($LASTEXITCODE -eq 0) {
                $Report.Rich = $true
                Write-SereneLog -Message "Python 'rich' library found." -Style "Success" -Indent 1
            }
            else {
                Write-SereneLog -Message "Python 'rich' library MISSING." -Style "Error" -Indent 1
                if ($Fix) {
                    Write-SereneLog -Message "Attempting to install 'rich'..." -Style "Warning" -Indent 2
                    python -m pip install rich
                    if ($?) {
                        $Report.Rich = $true
                        Write-SereneLog -Message "Installed 'rich' successfully." -Style "Success" -Indent 2
                    }
                }
            }
        }
        catch {
            Write-SereneLog -Message "Failed to check python modules." -Style "Error" -Indent 1
        }
    }
    else {
        Write-SereneLog -Message "Python NOT found in PATH." -Style "Error" -Indent 1
    }
    
    # 3. Check Script Path
    if (Test-Path $Script:RichRenderPath) {
        $Report.ExvsScript = $true
        Write-SereneLog -Message "EXVS.py bridge script found." -Style "Success" -Indent 1
    }
    else {
        Write-SereneLog -Message "EXVS.py bridge script MISSING at: $Script:RichRenderPath" -Style "Error" -Indent 1
    }
    
    # 4. Check Glyphs
    if (Get-Command Get-EXGlyph -ErrorAction SilentlyContinue) {
        $Report.Glyphs = $true
        Write-SereneLog -Message "Glyph system loaded." -Style "Success" -Indent 1
    }
    
    # Overall Status
    if ($Report.Python -and $Report.Rich -and $Report.ExvsScript) {
        $Report.Status = "Healthy"
    }
    elseif ($Report.Python -and -not $Report.Rich) {
        $Report.Status = "Degraded (Missing Libs)"
    }
    else {
        $Report.Status = "Critical Failure"
    }
    
    Write-SereneRule -Label "Diagnosis Complete" -Style "muted" | Out-Host

    return [PSCustomObject]$Report
}
