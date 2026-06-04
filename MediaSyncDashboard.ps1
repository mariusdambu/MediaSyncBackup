param(
    [string]$SourceRoot = "F:\",
    [string]$DestinationRoot = "G:\",
    [string]$TaskName = "Media F to G Mirror With Retention",
    [string]$SyncScript = (Join-Path $PSScriptRoot "MediaMirrorRetention.ps1"),
    [string]$VisibilityScriptsDir = (Join-Path $PSScriptRoot "DriveVisibility"),
    [int]$RetentionDays = 7,
    [int]$Threads = 1,
    [string]$IoRate = "80M",
    [string]$IoMaxSize = "8M",
    [string]$IoThreshold = "64M",
    [string]$ProcessPriority = "BelowNormal",
    [int]$LogRetentionDays = 30,
    [int]$LogRetentionCount = 60
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Normalize-Root {
    param([string]$Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (-not $fullPath.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
        $fullPath += [System.IO.Path]::DirectorySeparatorChar
    }
    return $fullPath
}

function Format-Bytes {
    param([double]$Bytes)

    if ($Bytes -ge 1TB) { return "{0:N2} TB" -f ($Bytes / 1TB) }
    if ($Bytes -ge 1GB) { return "{0:N2} GB" -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return "{0:N2} MB" -f ($Bytes / 1MB) }
    if ($Bytes -ge 1KB) { return "{0:N2} KB" -f ($Bytes / 1KB) }
    return "{0:N0} B" -f $Bytes
}

function Get-PowerShellPath {
    $windowsPowerShell = Join-Path $env:WINDIR "System32\WindowsPowerShell\v1.0\powershell.exe"
    if (Test-Path -LiteralPath $windowsPowerShell) {
        return $windowsPowerShell
    }
    return "powershell.exe"
}

function Get-DriveLetterMask {
    param([string]$Root)

    $driveRoot = [System.IO.Path]::GetPathRoot((Normalize-Root $Root))
    $letter = $driveRoot.Substring(0, 1).ToUpperInvariant()
    $index = [int][char]$letter - [int][char]'A'
    if ($index -lt 0 -or $index -gt 25) {
        return 0
    }
    return [int][math]::Pow(2, $index)
}

function Get-NoDrivesValue {
    param([ValidateSet("Machine", "User")][string]$Scope = "Machine")

    if ($Scope -eq "Machine") {
        $path = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    } else {
        $path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    }

    try {
        $value = (Get-ItemProperty -Path $path -Name "NoDrives" -ErrorAction Stop).NoDrives
        return [int]$value
    } catch {
        return 0
    }
}

function Get-DriveHiddenStatus {
    param([string]$Root)

    $mask = Get-DriveLetterMask -Root $Root
    if ($mask -eq 0) {
        return [pscustomobject]@{
            Machine = $false
            User = $false
        }
    }

    return [pscustomobject]@{
        Machine = (((Get-NoDrivesValue -Scope Machine) -band $mask) -ne 0)
        User = (((Get-NoDrivesValue -Scope User) -band $mask) -ne 0)
    }
}

function Set-CurrentUserDriveHidden {
    param(
        [string]$Root,
        [bool]$Hidden
    )

    $path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    $mask = Get-DriveLetterMask -Root $Root
    if ($mask -eq 0) {
        throw "No puedo calcular la letra del disco para '$Root'."
    }

    New-Item -Path $path -Force | Out-Null
    $current = Get-NoDrivesValue -Scope User
    if ($Hidden) {
        $newValue = $current -bor $mask
    } else {
        $newValue = $current -band (-bnot $mask)
    }

    if ($newValue -eq 0) {
        Remove-ItemProperty -Path $path -Name "NoDrives" -ErrorAction SilentlyContinue
    } else {
        New-ItemProperty -Path $path -Name "NoDrives" -PropertyType DWord -Value $newValue -Force | Out-Null
    }
}

function Get-TaskInfo {
    param([string]$Name)

    $stateMap = @{
        0 = "Desconocido"
        1 = "Deshabilitada"
        2 = "En cola"
        3 = "Lista"
        4 = "Ejecutandose"
    }

    try {
        $service = New-Object -ComObject Schedule.Service
        $service.Connect()
        $task = $service.GetFolder("\").GetTask($Name)
        $lastRun = $task.LastRunTime
        $nextRun = $task.NextRunTime
        if ($lastRun.Year -lt 2000) { $lastRunText = "Nunca" } else { $lastRunText = $lastRun.ToString("yyyy-MM-dd HH:mm:ss") }
        if ($nextRun.Year -lt 2000) { $nextRunText = "N/A" } else { $nextRunText = $nextRun.ToString("yyyy-MM-dd HH:mm:ss") }

        return [pscustomobject]@{
            Found = $true
            State = $stateMap[[int]$task.State]
            LastRun = $lastRunText
            LastResult = $task.LastTaskResult
            NextRun = $nextRunText
        }
    } catch {
        return [pscustomobject]@{
            Found = $false
            State = "No encontrada"
            LastRun = "N/A"
            LastResult = "N/A"
            NextRun = "N/A"
        }
    }
}

function Get-DriveSummary {
    param([string]$Root)

    try {
        $drive = [System.IO.DriveInfo]::new((Normalize-Root $Root))
        if (-not $drive.IsReady) {
            return "$Root no esta listo"
        }
        return "{0} {1} | {2} libres de {3} | {4}" -f $drive.Name, $drive.VolumeLabel, (Format-Bytes $drive.AvailableFreeSpace), (Format-Bytes $drive.TotalSize), $drive.DriveFormat
    } catch {
        return "$Root error: $($_.Exception.Message)"
    }
}

function Get-LatestLog {
    param([string]$LogRoot)

    if (-not (Test-Path -LiteralPath $LogRoot -PathType Container)) {
        return $null
    }
    return Get-ChildItem -LiteralPath $LogRoot -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

function Format-Elapsed {
    param([TimeSpan]$Elapsed)

    if ($Elapsed.TotalHours -ge 1) {
        return "{0:00}:{1:00}:{2:00}" -f [int]$Elapsed.TotalHours, $Elapsed.Minutes, $Elapsed.Seconds
    }
    return "{0:00}:{1:00}" -f $Elapsed.Minutes, $Elapsed.Seconds
}

function Get-LogRunStatus {
    param([string]$LogRoot)

    $latestLog = Get-LatestLog -LogRoot $LogRoot
    if ($null -eq $latestLog) {
        return "Sync: sin ejecuciones"
    }

    $tail = @(Get-Content -LiteralPath $latestLog.FullName -Tail 240 -ErrorAction SilentlyContinue)
    if ($tail.Count -eq 0) {
        return "Sync: log creado, esperando datos"
    }

    $done = $tail | Where-Object { $_ -match " DONE " } | Select-Object -Last 1
    if ($done) {
        return "Ultima sync: finalizada OK | $($latestLog.LastWriteTime.ToString('HH:mm:ss'))"
    }

    $errorLine = $tail | Where-Object { $_ -match " ERROR " -or $_ -match "Robocopy failed" } | Select-Object -Last 1
    if ($errorLine) {
        return "Ultima sync: ERROR | revisar log"
    }

    $robocopyStart = $tail | Where-Object { $_ -match "ROBOCOPY start" } | Select-Object -Last 1
    if ($robocopyStart) {
        return "Sync en marcha: copiando/verificando"
    }

    $precheckStart = $tail | Where-Object { $_ -match "PRECHECK start" } | Select-Object -Last 1
    if ($precheckStart) {
        return "Sync en marcha: revisando cambios"
    }

    $start = $tail | Where-Object { $_ -match " START " } | Select-Object -Last 1
    if ($start) {
        return "Sync iniciada: preparando copia"
    }

    return "Ultimo log: $($latestLog.LastWriteTime.ToString('HH:mm:ss'))"
}

function Get-LogSummary {
    param([string]$LogRoot)

    if (-not (Test-Path -LiteralPath $LogRoot -PathType Container)) {
        return "Sin carpeta de logs todavia"
    }

    $logs = @(Get-ChildItem -LiteralPath $LogRoot -File -Filter "MediaMirrorRetention-*.log" -ErrorAction SilentlyContinue)
    if ($logs.Count -eq 0) {
        return "Sin logs todavia"
    }

    $size = ($logs | Measure-Object -Property Length -Sum).Sum
    $newest = $logs | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    return "{0} logs | {1} | mas reciente: {2} | limite: {3} logs / {4} dias" -f $logs.Count, (Format-Bytes $size), $newest.LastWriteTime.ToString("yyyy-MM-dd HH:mm"), $LogRetentionCount, $LogRetentionDays
}

function Get-RetentionSummary {
    param([string]$RetentionRoot)

    if (-not (Test-Path -LiteralPath $RetentionRoot -PathType Container)) {
        return "Sin carpeta de retencion todavia"
    }

    $items = @(Get-ChildItem -LiteralPath $RetentionRoot -Force -ErrorAction SilentlyContinue)
    if ($items.Count -eq 0) {
        return "Retencion vacia"
    }

    $oldest = $items | Sort-Object LastWriteTime | Select-Object -First 1
    $newest = $items | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    return "{0} elementos | mas antiguo: {1} | mas reciente: {2}" -f $items.Count, $oldest.LastWriteTime.ToString("yyyy-MM-dd HH:mm"), $newest.LastWriteTime.ToString("yyyy-MM-dd HH:mm")
}

function Get-FolderSize {
    param([string]$Root)

    if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
        return 0
    }

    $total = [int64]0
    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push($Root)

    while ($stack.Count -gt 0) {
        $current = $stack.Pop()
        try {
            foreach ($dir in Get-ChildItem -LiteralPath $current -Directory -Force -ErrorAction Stop) {
                $stack.Push($dir.FullName)
            }
            foreach ($file in Get-ChildItem -LiteralPath $current -File -Force -ErrorAction Stop) {
                $total += $file.Length
            }
        } catch {
            continue
        }
    }

    return $total
}

function Remove-Retention {
    param(
        [string]$RetentionRoot,
        [switch]$All,
        [int]$OlderThanDays = 7
    )

    if (-not (Test-Path -LiteralPath $RetentionRoot -PathType Container)) {
        return 0
    }

    $cutoff = (Get-Date).AddDays(-$OlderThanDays)
    $removed = 0
    foreach ($item in Get-ChildItem -LiteralPath $RetentionRoot -Force -ErrorAction SilentlyContinue) {
        if ($All -or $item.LastWriteTime -lt $cutoff) {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force
            $removed++
        }
    }
    return $removed
}

function Remove-OldLogs {
    param(
        [string]$LogRoot,
        [int]$OlderThanDays = 30,
        [int]$KeepCount = 60
    )

    if (-not (Test-Path -LiteralPath $LogRoot -PathType Container)) {
        return 0
    }

    $logs = @(Get-ChildItem -LiteralPath $LogRoot -File -Filter "MediaMirrorRetention-*.log" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending)
    $keepPaths = @($logs | Select-Object -First $KeepCount | ForEach-Object { $_.FullName })
    $cutoff = (Get-Date).AddDays(-$OlderThanDays)
    $removed = 0

    foreach ($log in $logs) {
        $tooOld = $OlderThanDays -ge 0 -and $log.LastWriteTime -lt $cutoff
        $overCount = $KeepCount -ge 1 -and ($keepPaths -notcontains $log.FullName)
        if ($tooOld -or $overCount) {
            Remove-Item -LiteralPath $log.FullName -Force
            $removed++
        }
    }

    return $removed
}

function Open-Path {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        [System.Windows.Forms.MessageBox]::Show("No existe: $Path", "Media Sync", "OK", "Warning") | Out-Null
        return
    }
    Start-Process explorer.exe -ArgumentList "`"$Path`""
}

function Open-AdminVisibilityShell {
    if (-not (Test-Path -LiteralPath $VisibilityScriptsDir -PathType Container)) {
        [System.Windows.Forms.MessageBox]::Show("No existe: $VisibilityScriptsDir", "Media Sync", "OK", "Warning") | Out-Null
        return
    }

    $powershell = Get-PowerShellPath
    $command = @"
Set-Location -LiteralPath '$VisibilityScriptsDir'
Write-Host ''
Write-Host 'Scripts de visibilidad de G:' -ForegroundColor Cyan
Write-Host ''
Write-Host 'Primero ejecuta:' -ForegroundColor Yellow
Write-Host 'Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass' -ForegroundColor White
Write-Host ''
Write-Host 'Para mostrar G:' -ForegroundColor Yellow
Write-Host '.\ShowBackupDriveG.ps1' -ForegroundColor White
Write-Host ''
Write-Host 'Para ocultar G:' -ForegroundColor Yellow
Write-Host '.\HideBackupDriveG.ps1' -ForegroundColor White
Write-Host ''
"@

    Start-Process -FilePath $powershell -ArgumentList @("-NoExit", "-Command", $command) -Verb RunAs
}

function Show-Error {
    param([string]$Message)
    [System.Windows.Forms.MessageBox]::Show($Message, "Media Sync", "OK", "Error") | Out-Null
}

$SourceRoot = Normalize-Root $SourceRoot
$DestinationRoot = Normalize-Root $DestinationRoot
$RetentionRoot = Join-Path $DestinationRoot "_Media_Retention"
$LogRoot = Join-Path $DestinationRoot "_Media_Sync_Logs"
$script:ManualSyncProcess = $null
$script:ManualSyncStartedAt = $null

[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = "Media Sync Dashboard"
$form.StartPosition = "CenterScreen"
$form.Size = New-Object System.Drawing.Size(1020, 740)
$form.MinimumSize = New-Object System.Drawing.Size(900, 620)

$fontNormal = New-Object System.Drawing.Font("Segoe UI", 9)
$fontMono = New-Object System.Drawing.Font("Consolas", 9)
$form.Font = $fontNormal

$statusBox = New-Object System.Windows.Forms.GroupBox
$statusBox.Text = "Estado"
$statusBox.Location = New-Object System.Drawing.Point(12, 10)
$statusBox.Size = New-Object System.Drawing.Size(980, 150)
$statusBox.Anchor = "Top,Left,Right"
$form.Controls.Add($statusBox)

$lblSource = New-Object System.Windows.Forms.Label
$lblSource.Location = New-Object System.Drawing.Point(16, 28)
$lblSource.Size = New-Object System.Drawing.Size(940, 22)
$statusBox.Controls.Add($lblSource)

$lblDestination = New-Object System.Windows.Forms.Label
$lblDestination.Location = New-Object System.Drawing.Point(16, 52)
$lblDestination.Size = New-Object System.Drawing.Size(940, 22)
$statusBox.Controls.Add($lblDestination)

$lblTask = New-Object System.Windows.Forms.Label
$lblTask.Location = New-Object System.Drawing.Point(16, 76)
$lblTask.Size = New-Object System.Drawing.Size(940, 22)
$statusBox.Controls.Add($lblTask)

$lblRetention = New-Object System.Windows.Forms.Label
$lblRetention.Location = New-Object System.Drawing.Point(16, 100)
$lblRetention.Size = New-Object System.Drawing.Size(940, 22)
$statusBox.Controls.Add($lblRetention)

$lblRetentionSize = New-Object System.Windows.Forms.Label
$lblRetentionSize.Location = New-Object System.Drawing.Point(16, 124)
$lblRetentionSize.Size = New-Object System.Drawing.Size(940, 22)
$statusBox.Controls.Add($lblRetentionSize)

$buttonsBox = New-Object System.Windows.Forms.GroupBox
$buttonsBox.Text = "Control"
$buttonsBox.Location = New-Object System.Drawing.Point(12, 168)
$buttonsBox.Size = New-Object System.Drawing.Size(980, 120)
$buttonsBox.Anchor = "Top,Left,Right"
$form.Controls.Add($buttonsBox)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "Actualizar"
$btnRefresh.Location = New-Object System.Drawing.Point(16, 28)
$btnRefresh.Size = New-Object System.Drawing.Size(120, 32)
$buttonsBox.Controls.Add($btnRefresh)

$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = "Sincronizar ahora"
$btnRun.Location = New-Object System.Drawing.Point(146, 28)
$btnRun.Size = New-Object System.Drawing.Size(150, 32)
$buttonsBox.Controls.Add($btnRun)

$btnTask = New-Object System.Windows.Forms.Button
$btnTask.Text = "Abrir tarea"
$btnTask.Location = New-Object System.Drawing.Point(306, 28)
$btnTask.Size = New-Object System.Drawing.Size(110, 32)
$buttonsBox.Controls.Add($btnTask)

$btnLogs = New-Object System.Windows.Forms.Button
$btnLogs.Text = "Abrir logs"
$btnLogs.Location = New-Object System.Drawing.Point(426, 28)
$btnLogs.Size = New-Object System.Drawing.Size(110, 32)
$buttonsBox.Controls.Add($btnLogs)

$btnRetention = New-Object System.Windows.Forms.Button
$btnRetention.Text = "Abrir retencion"
$btnRetention.Location = New-Object System.Drawing.Point(546, 28)
$btnRetention.Size = New-Object System.Drawing.Size(130, 32)
$buttonsBox.Controls.Add($btnRetention)

$btnCalcSize = New-Object System.Windows.Forms.Button
$btnCalcSize.Text = "Calcular tamano"
$btnCalcSize.Location = New-Object System.Drawing.Point(686, 28)
$btnCalcSize.Size = New-Object System.Drawing.Size(140, 32)
$buttonsBox.Controls.Add($btnCalcSize)

$btnCleanLogs = New-Object System.Windows.Forms.Button
$btnCleanLogs.Text = "Limpiar logs"
$btnCleanLogs.Location = New-Object System.Drawing.Point(836, 28)
$btnCleanLogs.Size = New-Object System.Drawing.Size(130, 32)
$buttonsBox.Controls.Add($btnCleanLogs)

$lblDays = New-Object System.Windows.Forms.Label
$lblDays.Text = "Dias de retencion:"
$lblDays.Location = New-Object System.Drawing.Point(16, 76)
$lblDays.Size = New-Object System.Drawing.Size(120, 22)
$buttonsBox.Controls.Add($lblDays)

$txtRetentionDays = New-Object System.Windows.Forms.TextBox
$txtRetentionDays.Text = "$RetentionDays"
$txtRetentionDays.Location = New-Object System.Drawing.Point(136, 73)
$txtRetentionDays.Size = New-Object System.Drawing.Size(44, 24)
$buttonsBox.Controls.Add($txtRetentionDays)

$btnCleanExpired = New-Object System.Windows.Forms.Button
$btnCleanExpired.Text = "Limpiar vencidos"
$btnCleanExpired.Location = New-Object System.Drawing.Point(196, 68)
$btnCleanExpired.Size = New-Object System.Drawing.Size(140, 32)
$buttonsBox.Controls.Add($btnCleanExpired)

$btnCleanAll = New-Object System.Windows.Forms.Button
$btnCleanAll.Text = "Vaciar retencion ahora"
$btnCleanAll.Location = New-Object System.Drawing.Point(346, 68)
$btnCleanAll.Size = New-Object System.Drawing.Size(170, 32)
$buttonsBox.Controls.Add($btnCleanAll)

$btnAdminShell = New-Object System.Windows.Forms.Button
$btnAdminShell.Text = "PowerShell admin"
$btnAdminShell.Location = New-Object System.Drawing.Point(536, 68)
$btnAdminShell.Size = New-Object System.Drawing.Size(150, 32)
$buttonsBox.Controls.Add($btnAdminShell)

$lblRunInfo = New-Object System.Windows.Forms.Label
$lblRunInfo.Location = New-Object System.Drawing.Point(700, 68)
$lblRunInfo.Size = New-Object System.Drawing.Size(260, 44)
$buttonsBox.Controls.Add($lblRunInfo)

$logBox = New-Object System.Windows.Forms.GroupBox
$logBox.Text = "Ultimo log"
$logBox.Location = New-Object System.Drawing.Point(12, 296)
$logBox.Size = New-Object System.Drawing.Size(980, 390)
$logBox.Anchor = "Top,Bottom,Left,Right"
$form.Controls.Add($logBox)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ScrollBars = "Both"
$txtLog.ReadOnly = $true
$txtLog.WordWrap = $false
$txtLog.Font = $fontMono
$txtLog.Location = New-Object System.Drawing.Point(12, 24)
$txtLog.Size = New-Object System.Drawing.Size(956, 350)
$txtLog.Anchor = "Top,Bottom,Left,Right"
$logBox.Controls.Add($txtLog)

function Refresh-Dashboard {
    try {
        $lblSource.Text = "Origen:      $(Get-DriveSummary $SourceRoot)"
        $lblDestination.Text = "Destino:     $(Get-DriveSummary $DestinationRoot)"

        $taskInfo = Get-TaskInfo -Name $TaskName
        $lblTask.Text = "Tarea:       $TaskName | $($taskInfo.State) | ultimo: $($taskInfo.LastRun) | resultado: $($taskInfo.LastResult)"
        $lblRetention.Text = "Retencion:   $(Get-RetentionSummary $RetentionRoot)"
        $lblRetentionSize.Text = "Logs:        $(Get-LogSummary $LogRoot)"

        $latestLog = Get-LatestLog -LogRoot $LogRoot
        if ($null -eq $latestLog) {
            $txtLog.Text = "No hay logs todavia."
        } else {
            $tail = Get-Content -LiteralPath $latestLog.FullName -Tail 180 -ErrorAction SilentlyContinue
            $txtLog.Text = "Archivo: $($latestLog.FullName)`r`n`r`n" + ($tail -join "`r`n")
        }

        if ($null -eq $script:ManualSyncProcess) {
            $lblRunInfo.Text = Get-LogRunStatus -LogRoot $LogRoot
        }
    } catch {
        Show-Error $_.Exception.Message
    }
}

function Update-ManualSyncState {
    if ($null -eq $script:ManualSyncProcess) {
        $btnRun.Enabled = $true
        return
    }

    try {
        $script:ManualSyncProcess.Refresh()
        $elapsed = (Get-Date) - $script:ManualSyncStartedAt

        if (-not $script:ManualSyncProcess.HasExited) {
            $btnRun.Enabled = $false
            $lblRunInfo.Text = "Sync en marcha | inicio $($script:ManualSyncStartedAt.ToString('HH:mm:ss')) | $(Format-Elapsed $elapsed)"
            return
        }

        $exitCode = $script:ManualSyncProcess.ExitCode
        $script:ManualSyncProcess.Dispose()
        $script:ManualSyncProcess = $null
        $btnRun.Enabled = $true

        if ($exitCode -eq 0) {
            $lblRunInfo.Text = "Sync finalizada OK | $(Format-Elapsed $elapsed)"
        } else {
            $lblRunInfo.Text = "Sync termino con error $exitCode | revisar log"
        }

        Refresh-Dashboard
    } catch {
        $btnRun.Enabled = $true
        $lblRunInfo.Text = "Sync: no puedo leer el proceso | revisar log"
    }
}

$btnRefresh.Add_Click({
    Refresh-Dashboard
    Update-ManualSyncState
})

$btnRun.Add_Click({
    try {
        if (-not (Test-Path -LiteralPath $SyncScript -PathType Leaf)) {
            Show-Error "No encuentro el script: $SyncScript"
            return
        }

        $days = [int]$txtRetentionDays.Text
        if ($days -lt 1) {
            Show-Error "Usa al menos 1 dia de retencion para la sincronizacion normal."
            return
        }

        $answer = [System.Windows.Forms.MessageBox]::Show(
            "Lanzar sincronizacion ahora?`r`n`r`nOrigen: $SourceRoot`r`nDestino: $DestinationRoot`r`nRetencion: $days dias`r`nModo suave: $Threads hilo(s), limite $IoRate, prioridad $ProcessPriority",
            "Media Sync",
            "YesNo",
            "Question"
        )
        if ($answer -ne "Yes") { return }

        $powershell = Get-PowerShellPath
        $process = Start-Process -FilePath $powershell -ArgumentList @(
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-WindowStyle",
            "Hidden",
            "-File",
            $SyncScript,
            "-SourceRoot",
            $SourceRoot,
            "-DestinationRoot",
            $DestinationRoot,
            "-RetentionDays",
            "$days",
            "-Threads",
            "$Threads",
            "-IoRate",
            "$IoRate",
            "-IoMaxSize",
            "$IoMaxSize",
            "-IoThreshold",
            "$IoThreshold",
            "-ProcessPriority",
            "$ProcessPriority",
            "-LogRetentionDays",
            "$LogRetentionDays",
            "-LogRetentionCount",
            "$LogRetentionCount"
        ) -WindowStyle Hidden -PassThru

        $script:ManualSyncProcess = $process
        $script:ManualSyncStartedAt = Get-Date
        $btnRun.Enabled = $false
        $lblRunInfo.Text = "Sync iniciada | $($script:ManualSyncStartedAt.ToString('HH:mm:ss')) | PID $($process.Id)"
        Start-Sleep -Milliseconds 300
        Refresh-Dashboard
        Update-ManualSyncState
    } catch {
        Show-Error $_.Exception.Message
    }
})

$btnTask.Add_Click({
    Start-Process taskschd.msc
})

$btnLogs.Add_Click({
    Open-Path $LogRoot
})

$btnRetention.Add_Click({
    Open-Path $RetentionRoot
})

$btnCalcSize.Add_Click({
    try {
        $lblRetentionSize.Text = "Calculando tamano de retencion..."
        $form.Refresh()
        $size = Get-FolderSize -Root $RetentionRoot
        $lblRetentionSize.Text = "Tamano retencion: $(Format-Bytes $size) | Logs: $(Get-LogSummary $LogRoot)"
    } catch {
        Show-Error $_.Exception.Message
    }
})

$btnCleanLogs.Add_Click({
    try {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "Limpiar logs antiguos?`r`n`r`nSe conservaran como maximo $LogRetentionCount logs y solo los ultimos $LogRetentionDays dias.",
            "Media Sync",
            "YesNo",
            "Question"
        )
        if ($answer -ne "Yes") { return }

        $removed = Remove-OldLogs -LogRoot $LogRoot -OlderThanDays $LogRetentionDays -KeepCount $LogRetentionCount
        $lblRunInfo.Text = "Logs limpiados: $removed"
        Refresh-Dashboard
    } catch {
        Show-Error $_.Exception.Message
    }
})

$btnAdminShell.Add_Click({
    try {
        Open-AdminVisibilityShell
        $lblRunInfo.Text = "PowerShell admin abierto"
    } catch {
        Show-Error $_.Exception.Message
    }
})

$btnCleanExpired.Add_Click({
    try {
        $days = [int]$txtRetentionDays.Text
        if ($days -lt 0) {
            Show-Error "Los dias no pueden ser negativos."
            return
        }

        $answer = [System.Windows.Forms.MessageBox]::Show(
            "Borrar de la retencion lo que tenga mas de $days dias?",
            "Media Sync",
            "YesNo",
            "Warning"
        )
        if ($answer -ne "Yes") { return }

        $removed = Remove-Retention -RetentionRoot $RetentionRoot -OlderThanDays $days
        $lblRunInfo.Text = "Retencion limpiada: $removed elementos"
        Refresh-Dashboard
    } catch {
        Show-Error $_.Exception.Message
    }
})

$btnCleanAll.Add_Click({
    try {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "Esto borra TODA la retencion ahora mismo.`r`n`r`nNo borra F:\ ni el espejo actual de G:\, solo G:\_Media_Retention.`r`n`r`nContinuar?",
            "Media Sync",
            "YesNo",
            "Warning"
        )
        if ($answer -ne "Yes") { return }

        $answer2 = [System.Windows.Forms.MessageBox]::Show(
            "Confirmacion final: vaciar G:\_Media_Retention?",
            "Media Sync",
            "YesNo",
            "Warning"
        )
        if ($answer2 -ne "Yes") { return }

        $removed = Remove-Retention -RetentionRoot $RetentionRoot -All
        $lblRunInfo.Text = "Retencion vaciada: $removed elementos"
        Refresh-Dashboard
    } catch {
        Show-Error $_.Exception.Message
    }
})

$syncTimer = New-Object System.Windows.Forms.Timer
$syncTimer.Interval = 3000
$syncTimer.Add_Tick({
    Refresh-Dashboard
    Update-ManualSyncState
})
$syncTimer.Start()

Refresh-Dashboard
[void]$form.ShowDialog()
