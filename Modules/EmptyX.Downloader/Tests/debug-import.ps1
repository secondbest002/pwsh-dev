Write-Host "1. Testing EmptyX.Core..."
try { Import-Module "..\EmptyX.Core\EmptyX.Core.psd1" -Force; Write-Host "   OK" } catch { Write-Host "   FAIL: $_" }

Write-Host "2. Testing EmptyX.Theme..."
try { Import-Module "..\EmptyX.Theme\EmptyX.Theme.psd1" -Force; Write-Host "   OK" } catch { Write-Host "   FAIL: $_" }

Write-Host "3. Testing EmptyX.Downloader..."
try { Import-Module "..\EmptyX.Downloader\EmptyX.Downloader.psd1" -Force; Write-Host "   OK" } catch { Write-Host "   FAIL: $_" }
