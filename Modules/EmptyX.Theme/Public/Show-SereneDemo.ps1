function Show-SereneDemo {
    <#
    .SYNOPSIS
    Runs a visual demonstration of the EXVS/Serene Theme system.
    
    .DESCRIPTION
    Showcases all major visual components: Palettes, Glpyhs, Panels, 
    Tables, Charts, Progress Bars, and Interactive Prompts.
    
    .EXAMPLE
    Show-SereneDemo
    #>
    [CmdletBinding()]
    param()
    
    Clear-Host
    Write-SereneHeader -Title "EmptyX Visual System" -Subtitle "Serene Theme Demo" -Icon "󰂟"
    Write-Host ""
    
    # 1. Palette Verification
    Write-SereneRule -Label "Color Palette"
    $Palette = Get-SerenePalette
    $Rows = @()
    foreach ($Key in $Palette.Keys) {
        $Color = $Palette[$Key]
        $Rows += , @($Key, "[$Color]████████ $Color`[/]")
    }
    Write-SereneTable -Title "Active Palette" -Columns @("Token", "Preview") -Rows $Rows -Style "Rounded"
    
    Start-Sleep -Seconds 1
    
    # 2. Components Showcase
    Write-SereneRule -Label "Structural Components"
    
    Write-SereneBox -Title "Standard Box" -Content "This is a basic content box.`nIt supports multi-line text and [accent]rich formatting[/accent]." -ParseMarkup
    
    Write-SereneList -Title "Project Structure" -Items @{
        "Source" = @("Main.ps1", "Helpers.psm1")
        "Tests"  = @("Unit.tests.ps1", "Integration.tests.ps1")
        "Docs"   = @("Readme.md", "License")
    }
    
    Start-Sleep -Seconds 1
    
    # 3. Analytics
    Write-SereneRule -Label "Analytics & Data"
    
    Write-SereneChart -Title "System Load" -Values @{
        "CPU"     = 45
        "Memory"  = 72
        "Disk"    = 23
        "Network" = 12
    }
    
    Write-SereneBreakdown -Title "Storage Usage" -Items @(
        @{Label = "System"; Value = 30; Color = "primary" }
        @{Label = "Data"; Value = 50; Color = "success" }
        @{Label = "Free"; Value = 20; Color = "muted" }
    )
    
    Start-Sleep -Seconds 1
    
    # 4. Animations
    Write-SereneRule -Label "Animations"
    
    Write-SereneSpinner -Message "Simulating work..." -Duration 2
    Write-SereneProgress -Total 100 -Label "Downloading Assets" -Duration 2 -Color "accent"
    
    Write-SereneStatus -Message "Demo Completed Successfully" -Status "success" -Detail "Ready for use"
    Write-Host ""
}
