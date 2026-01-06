# Lesson: gallery-dl Pathing Integration

**Context**: Integrating external tools like `gallery-dl` into a structured PowerShell module.
**Problem**: `gallery-dl` by default appends its own directory structure (e.g., `extractor/username`) to the destination path. If your module already calculates a precise path like `.../TikTok/Username`, using `gallery-dl -d $Path` results in a messy "Double Path": `.../TikTok/Username/tiktok/username/`.

**Solution**: The "Targeted Working Directory" Pattern.

1.  **Force Flat Output**: Use `--destination .` to tell the tool "dump everything exactly where you are".
2.  **Control the Context**: Use `Start-Process -WorkingDirectory $TargetFolder`.

## Anti-Pattern (Don't do this)
```powershell
# Result: C:\Downloads\TikTok\User\tiktok\user\file.mp4
$Args = @($Url, "-d", $OutputPath)
Start-Process "gallery-dl" $Args
```

## Serene Pattern (Do this)
```powershell
# Result: C:\Downloads\TikTok\User\file.mp4
if (-not (Test-Path $OutputPath)) { New-Item ... }

$Args = @($Url, "--destination", ".")
Start-Process "gallery-dl" $Args -WorkingDirectory $OutputPath
```

**Key Takeaway**: When wrapping opinionated CLI tools, strictly control their execution environment (CWD) to enforce your own architectural standards.
