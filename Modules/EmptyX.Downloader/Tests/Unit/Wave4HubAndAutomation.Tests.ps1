# Tests/Unit/Wave4HubAndAutomation.Tests.ps1
# ==============================================================================
#  Wave 4 (BP 21) TDD Tests: dl-hub, dl-sync, & DLBatchCompleted Notifications
# ==============================================================================

BeforeAll {
    $script:ModulePath = Resolve-Path "$PSScriptRoot/../../EmptyX.Downloader.psd1"
    Import-Module $script:ModulePath -Force -ErrorAction Stop
}

Describe "Wave 4 (BP 21): Exports, Aliases & Notification Config Keys" {
    It "Exports Start-DLHub (dl-hub), Sync-DLAll (dl-sync), and Send-DLNotification" {
        Get-Command -Name "Start-DLHub" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        (Get-Alias -Name "dl-hub" -ErrorAction SilentlyContinue).Definition | Should -Be "Start-DLHub"

        Get-Command -Name "Sync-DLAll" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        (Get-Alias -Name "dl-sync" -ErrorAction SilentlyContinue).Definition | Should -Be "Sync-DLAll"

        Get-Command -Name "Send-DLNotification" -Module "EmptyX.Downloader" -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It "Includes EnableNotifications and NotificationMinSeconds in Get-DLConfig defaults" {
        { Get-DLConfig -Key "EnableNotifications" } | Should -Not -Throw
        { Get-DLConfig -Key "NotificationMinSeconds" } | Should -Not -Throw
    }
}

Describe "Wave 4 (BP 21): Windows Toast Notifications (Notifications.ps1)" {
    It "Send-DLNotification -DryRun escapes XML characters safely and returns structured result" {
        $Res = Send-DLNotification -Title "Sync <Done> & Ready" -Message "3 downloaded, 0 failed" -DryRun -PassThru
        $Res | Should -Not -BeNullOrEmpty
        $Res.Sent | Should -BeFalse
        $Res.Channel | Should -Be "DryRun"
        $Res.Xml | Should -Match "Sync &lt;Done&gt; &amp; Ready"
    }
}

Describe "Wave 4 (BP 21): Multi-Platform Sync (Sync-DLAll / dl-sync)" {
    It "Runs all three platform syncs, isolates a failure in one, and publishes DLBatchCompleted" {
        InModuleScope "EmptyX.Downloader" {
            $script:Ran = [System.Collections.Generic.List[string]]::new()
            $script:CombinedEvent = $null

            Mock Sync-Instagram {
                $script:Ran.Add("Instagram")
                return [PSCustomObject]@{ Success = $true; Downloaded = 2; Failed = 0 }
            }
            Mock Sync-MissAV {
                $script:Ran.Add("MissAV")
                throw "Simulated MissAV network blip"
            }
            Mock Sync-LeakGallery {
                $script:Ran.Add("LeakGallery")
                return [PSCustomObject]@{ Success = $true; Downloaded = 4; Failed = 0 }
            }
            Mock Publish-EXEvent {
                param($EventName, $Data)
                if ($EventName -eq "DLBatchCompleted") { $script:CombinedEvent = $Data }
            }

            $Res = @(Sync-DLAll -DryRun -PassThru)
            $Res.Count | Should -Be 3
            $script:Ran | Should -Contain "Instagram"
            $script:Ran | Should -Contain "MissAV"
            $script:Ran | Should -Contain "LeakGallery"

            $MissRes = $Res | Where-Object { $_.Platform -eq "MissAV" }
            $MissRes.Success | Should -BeFalse
            $MissRes.Error | Should -Match "Simulated MissAV"

            $script:CombinedEvent | Should -Not -BeNullOrEmpty
            $script:CombinedEvent.Source | Should -Be "SyncAll"
        }
    }
}

Describe "Wave 4 (BP 21): Unified Control Center (Start-DLHub / dl-hub)" {
    It "Returns hub snapshot on -Action Summary -PassThru and routes -Action Clipboard to Invoke-DLBatch -FromClipboard" {
        InModuleScope "EmptyX.Downloader" {
            $script:ClipRouted = $false
            Mock Test-DLHealth { return [PSCustomObject]@{ Healthy = $true; Tools = @{}; DiskChecks = @() } }
            Mock Get-DLPartial { return @() }
            Mock Invoke-DLBatch {
                param($FromClipboard)
                if ($FromClipboard) { $script:ClipRouted = $true }
                return @([PSCustomObject]@{ Success = $true; Target = "https://instagram.com/nasa" })
            }

            $Snap = Start-DLHub -Action Summary -PassThru
            $Snap | Should -Not -BeNullOrEmpty
            $Snap.Health.Healthy | Should -BeTrue
            $Snap.PendingFailed | Should -Be 0

            $null = Start-DLHub -Action Clipboard -PassThru
            $script:ClipRouted | Should -BeTrue
        }
    }
}
