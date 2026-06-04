param(
    [string]$SourceRoot = "F:\",
    [string]$DestinationRoot = "G:\",
    [string]$TaskName = "Media F to G Mirror With Retention",
    [int]$RetentionDays = 7,
    [int]$Threads = 1,
    [string]$IoRate = "80M",
    [string]$IoMaxSize = "8M",
    [string]$IoThreshold = "64M",
    [string]$ProcessPriority = "BelowNormal",
    [int]$LogRetentionDays = 30,
    [int]$LogRetentionCount = 60,
    [switch]$NoShortcut
)

$ErrorActionPreference = "Stop"

$kitRoot = $PSScriptRoot
$syncScript = Join-Path $kitRoot "MediaMirrorRetention.ps1"
$dashboardScript = Join-Path $kitRoot "MediaSyncDashboard.ps1"
$iconPath = Join-Path $kitRoot "Assets\MediaSyncDashboard.ico"
$powershell = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"

foreach ($required in @($syncScript, $dashboardScript, $powershell)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
        throw "Required file not found: $required"
    }
}

$taskArguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -SourceRoot {1} -DestinationRoot {2} -RetentionDays {3} -Threads {4} -IoRate {5} -IoMaxSize {6} -IoThreshold {7} -ProcessPriority {8} -LogRetentionDays {9} -LogRetentionCount {10}' -f $syncScript, $SourceRoot, $DestinationRoot, $RetentionDays, $Threads, $IoRate, $IoMaxSize, $IoThreshold, $ProcessPriority, $LogRetentionDays, $LogRetentionCount
$description = "Mirror $SourceRoot to $DestinationRoot with $RetentionDays-day retention. Installed from $kitRoot."

function Escape-XmlText {
    param([string]$Text)
    return [System.Security.SecurityElement]::Escape($Text)
}

$taskXml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Date>$(Get-Date -Format "yyyy-MM-ddTHH:mm:ss")</Date>
    <Author>$(Escape-XmlText $env:USERNAME)</Author>
    <Description>$(Escape-XmlText $description)</Description>
  </RegistrationInfo>
  <Triggers>
    <IdleTrigger>
      <Enabled>true</Enabled>
    </IdleTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$(Escape-XmlText $env:USERNAME)</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <Duration>PT10M</Duration>
      <WaitTimeout>PT2H</WaitTimeout>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>true</RunOnlyIfIdle>
    <ExecutionTimeLimit>PT8H</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>$(Escape-XmlText $powershell)</Command>
      <Arguments>$(Escape-XmlText $taskArguments)</Arguments>
    </Exec>
  </Actions>
</Task>
"@

Register-ScheduledTask -TaskName $TaskName -TaskPath "\" -Xml $taskXml -Force | Out-Null

if (-not $NoShortcut) {
    $desktop = [Environment]::GetFolderPath("Desktop")
    if ([string]::IsNullOrWhiteSpace($desktop)) {
        $desktop = Join-Path $env:USERPROFILE "Desktop"
    }

    $shortcutPath = Join-Path $desktop "Media Sync Dashboard.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $powershell
    $shortcut.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}"' -f $dashboardScript
    $shortcut.WorkingDirectory = $kitRoot
    if (Test-Path -LiteralPath $iconPath -PathType Leaf) {
        $shortcut.IconLocation = "$iconPath,0"
    }
    $shortcut.Save()
}

$installedTask = Get-ScheduledTask -TaskName $TaskName -TaskPath "\"
[pscustomobject]@{
    Installed = $true
    TaskName = $installedTask.TaskName
    State = $installedTask.State
    Execute = $installedTask.Actions.Execute
    Arguments = $installedTask.Actions.Arguments
    Dashboard = $dashboardScript
    ShortcutCreated = (-not $NoShortcut)
}
