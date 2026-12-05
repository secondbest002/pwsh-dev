# ==============================================================================
#  Notifications.ps1 :: Native Windows Toast Notifications for DLBatchCompleted
# ==============================================================================

function Send-DLNotification {
    <#
    .SYNOPSIS
        Sends a native Windows Toast notification with XML-escaped text.
    .DESCRIPTION
        Builds a WinRT ToastGeneric XML payload (zero external module dependencies).
        Supports -DryRun for offline/headless testing and degrades cleanly when WinRT
        toast APIs are unavailable.
    .EXAMPLE
        Send-DLNotification -Title "EmptyX Sync" -Message "12 downloaded, 0 failed"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$Message,

        [switch]$DryRun,

        [switch]$PassThru
    )

    $EscTitle = [System.Security.SecurityElement]::Escape($Title)
    $EscMsg = [System.Security.SecurityElement]::Escape($Message)
    $ToastXml = "<toast><visual><binding template='ToastGeneric'><text>$EscTitle</text><text>$EscMsg</text></binding></visual></toast>"

    if ($DryRun) {
        $Result = [PSCustomObject]@{
            Sent    = $false
            Channel = 'DryRun'
            Title   = $Title
            Message = $Message
            Xml     = $ToastXml
        }
        if ($PassThru) { return $Result }
        return
    }

    $Sent = $false
    $Channel = 'Unavailable'
    try {
        $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $Doc = New-Object Windows.Data.Xml.Dom.XmlDocument
        $Doc.LoadXml($ToastXml)
        $Toast = [Windows.UI.Notifications.ToastNotification]::new($Doc)
        $AppId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($AppId).Show($Toast)
        $Sent = $true
        $Channel = 'WindowsToast'
    }
    catch {
        Write-Verbose "[Notifications] Windows Toast unavailable: $_"
    }

    if ($PassThru) {
        return [PSCustomObject]@{
            Sent    = $Sent
            Channel = $Channel
            Title   = $Title
            Message = $Message
            Xml     = $ToastXml
        }
    }
}

function Register-DLNotificationListener {
    <#
    .SYNOPSIS
        Subscribes a lightweight Windows Toast handler to the DLBatchCompleted EventBus event.
    #>
    [CmdletBinding()]
    param()

    if (-not (Get-Command -Name 'Register-EXEvent' -ErrorAction SilentlyContinue)) {
        return $false
    }

    Register-EXEvent -EventName 'DLBatchCompleted' -ScriptBlock {
        param($Data)
        $Enabled = $true
        $MinSecs = 30
        if (Get-Command -Name 'Get-DLConfig' -ErrorAction SilentlyContinue) {
            $CfgEn = Get-DLConfig -Key 'EnableNotifications'
            if ($null -ne $CfgEn) { $Enabled = [bool]$CfgEn }
            $CfgMin = Get-DLConfig -Key 'NotificationMinSeconds'
            if ($null -ne $CfgMin) { $MinSecs = [int]$CfgMin }
        }
        if (-not $Enabled) { return }

        $DurMs = if ($Data -and $Data.DurationMs) { [int]$Data.DurationMs } else { 0 }
        $Failed = if ($Data -and $Data.Failed) { [int]$Data.Failed } else { 0 }
        $Downloaded = if ($Data -and $Data.Downloaded) { [int]$Data.Downloaded } else { 0 }
        $Source = if ($Data -and $Data.Source) { [string]$Data.Source } else { 'Downloader' }

        if ($Failed -gt 0 -or $DurMs -ge ($MinSecs * 1000)) {
            Send-DLNotification -Title "EmptyX $Source Complete" -Message "$Downloaded downloaded, $Failed failed"
        }
    }
    return $true
}
