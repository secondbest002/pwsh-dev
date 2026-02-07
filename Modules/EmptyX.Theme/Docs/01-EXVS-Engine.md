# 🎨 EXVS Engine Manual

> **Module**: `EmptyX.Theme`
> **Renderer**: Python `rich` library (via `Invoke-EXVS`)

The **EmptyX Visual System (EXVS)** is an abstraction layer that allows PowerShell scripts to render "Serene" TUI components. It ensures consistency across all modules.

## 🖼️ Component Catalog

### 1. Panels & Boxes
Draw floating, rounded panels with titles and content.
```powershell
Write-SereneBox -Title "Status" -Content "System Online" -Color "cyan"
```

### 2. Data Tables
Display structured data clearly. Be sure to pass an array of objects.
```powershell
$Data = Get-Process | Select-Object -First 5 Name, Id, CPU
Write-SereneTable -Data $Data -Title "Top Processes"
```

### 3. Progress Bars
Show usage or completion percentage.
```powershell
Write-SereneProgress -Percent 45 -Message "Downloading..." -Color "green"
```
*Note: For dynamic updates, see the `Invoke-EXVS -Mode progress` documentation.*

### 4. Spinners
Indicate background activity to the user.
```powershell
Write-SereneSpinner -Message "Thinking..." -Duration 2
```

### 5. Sparklines
Visualize data trends (e.g., download speed history).
```powershell
Write-SereneSparkline -Values @(1, 2, 5, 3, 4, 8) -Color "green"
```

---

## 🔧 Developer Integration
When building new modules, **NEVER** use `Write-Host`.

### The Golden Rule
Always check if a `Write-Serene*` wrapper exists. If not, use `Invoke-EXVS` directly.

### Theme Awareness
All components verify `Get-SerenePalette` to determine their colors. Using the engine guarantees your UI respects the user's chosen theme (Serene, Cyberpunk, or Minimal).
