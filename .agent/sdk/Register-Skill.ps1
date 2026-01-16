function Register-Skill {
    [CmdletBinding()]
    param()

    process {
        $manifestPath = "$PSScriptRoot\..\brain_manifest.json"
        if (-not (Test-Path $manifestPath)) { return }
        
        $json = Get-Content $manifestPath -Raw | ConvertFrom-Json
        $skills = Get-ChildItem "$PSScriptRoot\..\skills" -Recurse -Filter "SKILL.md"
        
        $skillList = @()
        foreach ($file in $skills) {
             $content = Get-Content $file.FullName -Raw
             if ($content -match "name: (.+)") { $name = $matches[1] }
             
             $skillList += @{
                id = $name
                path = $file.FullName
             }
        }
        
        $json | Add-Member -Name "skills" -Value $skillList -MemberType NoteProperty -Force
        $json | ConvertTo-Json -Depth 5 | Set-Content $manifestPath
        Write-SereneLog "Registered $($skillList.Count) skills in brain manifest."
    }
}
