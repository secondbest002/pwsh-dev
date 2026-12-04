# Tests/Unit/Queue.Tests.ps1
# ==============================================================================
#  Blueprint 06 Phase 1: Priority Queue, Lifecycle & Ghost Poll-Isolation Tests
#  Pester 5 | Strict Offline TDD
# ==============================================================================

BeforeAll {
    $script:ModuleRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
    $script:QueuePath = Join-Path $script:ModuleRoot "Private\Core\Queue.ps1"
    $script:GhostPath = Join-Path $script:ModuleRoot "Private\Core\Ghost.ps1"

    . $script:GhostPath
    . $script:QueuePath
    $Script:DLModuleRoot = $script:ModuleRoot
}

Describe "Blueprint 06 Phase 1: Priority Queue & Lifecycle (BP6-G01, BP6-G02)" {
    BeforeEach {
        Clear-DLQueue -Force 6>$null
        $Script:DLActiveJobs.Clear()
        $Script:DLCompletedJobs.Clear()
        $Script:DLQueueRunning = $false
        Mock Write-Host {}
    }

    It "Dequeues High priority items before earlier Normal items and stores -Preset" {
        $null = Add-DLQueueItem -Url "https://instagram.com/normal1" -Platform "Instagram" -Priority Normal
        $null = Add-DLQueueItem -Url "https://missav.com/ssis-123" -Platform "MissAV" -Priority High -Preset "Mobile-Compact"

        Get-DLQueueCount | Should -Be 2

        $First = $null
        $Dequeued1 = Try-DequeueDLItem -Item ([ref]$First)
        $Dequeued1 | Should -BeTrue
        $First.Priority | Should -Be "High"
        $First.Url | Should -Be "https://missav.com/ssis-123"
        $First.Preset | Should -Be "Mobile-Compact"

        $Second = $null
        $Dequeued2 = Try-DequeueDLItem -Item ([ref]$Second)
        $Dequeued2 | Should -BeTrue
        $Second.Priority | Should -Be "Normal"
        $Second.Url | Should -Be "https://instagram.com/normal1"

        Get-DLQueueCount | Should -Be 0
    }

    It "Projects active job fields from Entry.Item in Get-DLQueue (no null fields)" {
        $Now = Get-Date
        $Item = @{
            Id       = "active-job-001"
            Url      = "https://leakgallery.com/creator1/123"
            Platform = "LeakGallery"
            Priority = "High"
            Status   = "Downloading"
            AddedAt  = $Now
        }
        $Script:DLActiveJobs["active-job-001"] = @{
            Item = $Item
            Job  = [PSCustomObject]@{ State = "Running" }
        }

        $Rows = @(Get-DLQueue)
        $Rows.Count | Should -Be 1
        $Rows[0].Id | Should -Be "active-job-001"
        $Rows[0].Url | Should -Be "https://leakgallery.com/creator1/123"
        $Rows[0].Platform | Should -Be "LeakGallery"
        $Rows[0].Priority | Should -Be "High"
        $Rows[0].Status | Should -Be "Downloading"
        $Rows[0].AddedAt | Should -Be $Now
    }

    It "Honors Stop-DLQueue by halting new dispatches while finishing active jobs and never calls Invoke-GhostNap" {
        $null = Add-DLQueueItem -Url "https://instagram.com/first" -Platform "Instagram" -Priority Normal
        $null = Add-DLQueueItem -Url "https://instagram.com/second" -Platform "Instagram" -Priority Normal

        $script:DispatchedUrls = [System.Collections.Generic.List[string]]::new()
        $script:MockJobRunner = {
            param($ScriptBlock, $ArgumentList)
            $script:DispatchedUrls.Add($ArgumentList[0])
            # Trigger Stop-DLQueue while the first job is in-flight
            Stop-DLQueue
            return [PSCustomObject]@{
                Id        = 101
                State     = "Completed"
                ChildJobs = @()
            }
        }

        if (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue) {
            Mock Start-ThreadJob $script:MockJobRunner
        }
        Mock Start-Job $script:MockJobRunner
        Mock Receive-Job { return [PSCustomObject]@{ Status = "Success" } }
        Mock Remove-Job {}
        Mock Wait-Job {}
        Mock Start-Sleep {}
        Mock Invoke-GhostNap { throw "Queue poll loop must NOT call Invoke-GhostNap" }

        Start-DLQueue -MaxConcurrent 1

        $script:DispatchedUrls.Count | Should -Be 1
        $script:DispatchedUrls[0] | Should -Be "https://instagram.com/first"
        Get-DLQueueCount | Should -Be 1
        $Script:DLActiveJobs.Count | Should -Be 0
        $Script:DLCompletedJobs.Count | Should -Be 1
        Should -Invoke Invoke-GhostNap -Times 0
    }

    It "W3-A1: Exports Invoke-DLEngine so Start-DLQueue worker runspaces resolve it after Import-Module" {
        $ModuleManifest = Join-Path $PSScriptRoot "..\..\EmptyX.Downloader.psd1"
        Import-Module $ModuleManifest -Force
        $Exported = (Get-Module EmptyX.Downloader).ExportedFunctions.Keys
        $Exported | Should -Contain "Invoke-DLEngine"

        $Ps = [powershell]::Create()
        try {
            $null = $Ps.AddScript({
                param($ManifestPath)
                Import-Module $ManifestPath -Force
                $cmd = Get-Command -Name Invoke-DLEngine -ErrorAction SilentlyContinue
                return ($null -ne $cmd)
            }).AddArgument($ModuleManifest)
            $Resolved = $Ps.Invoke()
            $Ps.HadErrors | Should -BeFalse
            $Resolved[0] | Should -BeTrue
        }
        finally {
            $Ps.Dispose()
        }
    }
}

Describe "Blueprint 06 Phase 1: Ghost Engine Poll-Isolation (BP6-G02)" {
    BeforeEach {
        Mock Write-Host {}
        Mock Start-Sleep {}
        $Script:GhostActionCount = 0
        $Script:GhostNextCoffeeBreak = 1
    }

    It "Invoke-GhostNap -NoFatigue does not increment GhostActionCount or trigger Invoke-GhostSleep" {
        Mock Invoke-GhostSleep { throw "Invoke-GhostSleep must not be triggered when -NoFatigue is set" }

        Invoke-GhostNap -BaseSeconds 0.2 -Jitter 0.05 -NoFatigue

        $Script:GhostActionCount | Should -Be 0
        Should -Invoke Invoke-GhostSleep -Times 0
    }

    It "Invoke-GhostWait guards against zero or negative durations without calling Start-Sleep" {
        Invoke-GhostWait -Message "zero" -Seconds 0
        Invoke-GhostWait -Message "negative" -Seconds -3.5

        Should -Invoke Start-Sleep -Times 0
    }
}
