# Lesson 033: EXVS Stdout Pollution

## The Trap

When using EXVS components like `Write-SereneSpinner` or `Write-SereneProgress` inside a function that **returns a value**, the visual output gets captured as part of the return value.

```powershell
function Get-Data {
    Write-SereneSpinner -Message "Loading..." -Duration 1
    # Spinner output becomes part of return!
    return $ActualData
}

$result = Get-Data  # Contains spinner text + data!
```

This happens because **all stdout in a function becomes the return value** in PowerShell.

## The Solution

**Pattern 1: Pipe to Out-Null**
```powershell
function Invoke-TikTokHarvest {
    Write-SereneSpinner -Message "Scouting..." | Out-Null
    # Now only $urls is returned
    return $urls
}
```

**Pattern 2: Move Visuals Outside**
```powershell
Write-SereneSpinner -Message "Starting..." -Duration 1
$result = Get-Data  # Pure data, no pollution
```

**Pattern 3: Use Write-Host (last resort)**
```powershell
# Write-Host bypasses output stream
Write-Host "Progress: 50%"  
return $data
```

## The Why

PowerShell functions implicitly return **everything** written to the output stream. EXVS components that print to stdout (even via Python backend) add that output to the function's return value.

This creates **phantom data corruption** that's hard to debug because the spinner text is invisible in the variable but affects downstream processing.

> "EXVS is for humans, not pipelines. Keep them separate." — Lesson from Session S20260110_2009
