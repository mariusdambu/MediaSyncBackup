param(
    [string]$SourceRoot = "F:\",
    [string]$DestinationRoot = "G:\",
    [int]$RetentionDays = 7,
    [double]$RetentionMinutes = 0,
    [int]$Threads = 1,
    [string]$IoRate = "80M",
    [string]$IoMaxSize = "8M",
    [string]$IoThreshold = "64M",
    [ValidateSet("Idle", "BelowNormal", "Normal")]
    [string]$ProcessPriority = "BelowNormal",
    [int]$LogRetentionDays = 30,
    [int]$LogRetentionCount = 60
)

$ErrorActionPreference = "Stop"

try {
    [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = $ProcessPriority
} catch {
}

function Normalize-Root {
    param([string]$Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (-not $fullPath.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
        $fullPath += [System.IO.Path]::DirectorySeparatorChar
    }
    return $fullPath
}

function Get-RelativePathCompat {
    param(
        [string]$Root,
        [string]$Path
    )

    $rootFull = Normalize-Root $Root
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    if (-not $pathFull.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Path '$pathFull' is not inside root '$rootFull'."
    }
    return $pathFull.Substring($rootFull.Length)
}

function Test-UnderRoot {
    param(
        [string]$Root,
        [string]$Path
    )

    $rootFull = Normalize-Root $Root
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    return $pathFull.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)
}

function Write-Log {
    param([string]$Message)

    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding Unicode
}

trap {
    $message = $_.Exception.Message
    if ($script:LogFile) {
        try {
            Write-Log "ERROR $message"
        } catch {
        }
    }
    if ($script:LockStream) {
        try {
            $script:LockStream.Close()
            $script:LockStream.Dispose()
        } catch {
        }
    }
    Write-Error $message
    exit 1
}

function Get-Sha256Hex {
    param([string]$Text)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $hash = $sha.ComputeHash($bytes)
        return (($hash | ForEach-Object { $_.ToString("X2") }) -join "")
    } finally {
        $sha.Dispose()
    }
}

function Test-ExcludedPath {
    param([string]$Path)

    $full = [System.IO.Path]::GetFullPath($Path)
    foreach ($excluded in $script:ExcludedRoots) {
        if ($full.Equals($excluded.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
        if ($full.StartsWith((Normalize-Root $excluded), [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Get-FilesSafe {
    param([string]$Root)

    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push((Normalize-Root $Root))

    while ($stack.Count -gt 0) {
        $current = $stack.Pop()
        if (Test-ExcludedPath $current) {
            continue
        }

        try {
            $items = Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop
        } catch {
            Write-Log "WARN skip unreadable directory: $current ($($_.Exception.Message))"
            continue
        }

        foreach ($item in $items) {
            if (Test-ExcludedPath $item.FullName) {
                continue
            }

            if ($item.PSIsContainer) {
                $stack.Push($item.FullName)
            } else {
                $item
            }
        }
    }
}

function Get-DirectoriesSafe {
    param([string]$Root)

    $directories = New-Object System.Collections.Generic.List[string]
    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push((Normalize-Root $Root))

    while ($stack.Count -gt 0) {
        $current = $stack.Pop()
        if (Test-ExcludedPath $current) {
            continue
        }

        try {
            $items = Get-ChildItem -LiteralPath $current -Directory -Force -ErrorAction Stop
        } catch {
            Write-Log "WARN skip unreadable directory: $current ($($_.Exception.Message))"
            continue
        }

        foreach ($item in $items) {
            if (Test-ExcludedPath $item.FullName) {
                continue
            }
            $directories.Add($item.FullName)
            $stack.Push($item.FullName)
        }
    }

    return $directories
}

function Move-ToRetention {
    param(
        [string]$Path,
        [string]$RelativePath,
        [string]$RunRetentionRoot,
        [string]$Reason
    )

    $target = Join-Path $RunRetentionRoot $RelativePath
    $targetParent = Split-Path -Parent $target
    New-Item -ItemType Directory -Path $targetParent -Force | Out-Null

    if (Test-Path -LiteralPath $target) {
        $leaf = Split-Path -Leaf $target
        $parent = Split-Path -Parent $target
        $name = [System.IO.Path]::GetFileNameWithoutExtension($leaf)
        $ext = [System.IO.Path]::GetExtension($leaf)
        $target = Join-Path $parent ("{0}.{1}{2}" -f $name, (Get-Date -Format "yyyyMMddHHmmssfff"), $ext)
    }

    Move-Item -LiteralPath $Path -Destination $target -Force
    Write-Log "RETENTION $Reason '$RelativePath'"
}

$SourceRoot = Normalize-Root $SourceRoot
$DestinationRoot = Normalize-Root $DestinationRoot

if (-not (Test-Path -LiteralPath $SourceRoot -PathType Container)) {
    throw "Source root does not exist: $SourceRoot"
}
if (-not (Test-Path -LiteralPath $DestinationRoot -PathType Container)) {
    throw "Destination root does not exist: $DestinationRoot"
}
if ($SourceRoot.Equals($DestinationRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Source and destination must be different."
}
if (Test-UnderRoot -Root $SourceRoot -Path $DestinationRoot) {
    throw "Destination cannot be inside source."
}
if (Test-UnderRoot -Root $DestinationRoot -Path $SourceRoot) {
    throw "Source cannot be inside destination."
}

$lockKeyInput = "{0}|{1}" -f $SourceRoot.ToUpperInvariant(), $DestinationRoot.ToUpperInvariant()
$lockKey = (Get-Sha256Hex -Text $lockKeyInput).Substring(0, 16)
$lockPath = Join-Path ([System.IO.Path]::GetTempPath()) "MediaMirrorRetention-$lockKey.lock"
try {
    $script:LockStream = [System.IO.File]::Open(
        $lockPath,
        [System.IO.FileMode]::OpenOrCreate,
        [System.IO.FileAccess]::ReadWrite,
        [System.IO.FileShare]::None
    )
    $lockMessage = "PID=$PID started=$(Get-Date -Format o)"
    $lockData = [System.Text.Encoding]::UTF8.GetBytes($lockMessage)
    $script:LockStream.SetLength(0)
    $script:LockStream.Write($lockData, 0, $lockData.Length)
    $script:LockStream.Flush()
} catch {
    throw "Another MediaMirrorRetention sync is already running for $SourceRoot -> $DestinationRoot."
}

$RetentionRoot = Join-Path $DestinationRoot "_Media_Retention"
$LogRoot = Join-Path $DestinationRoot "_Media_Sync_Logs"
New-Item -ItemType Directory -Path $RetentionRoot -Force | Out-Null
New-Item -ItemType Directory -Path $LogRoot -Force | Out-Null

$script:ExcludedRoots = @(
    $RetentionRoot,
    $LogRoot,
    (Join-Path $DestinationRoot '$RECYCLE.BIN'),
    (Join-Path $DestinationRoot 'System Volume Information')
)

$script:LogFile = Join-Path $LogRoot ("MediaMirrorRetention-{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
$runStamp = Get-Date -Format "yyyyMMdd-HHmmss"
$RunRetentionRoot = Join-Path $RetentionRoot $runStamp

if ($RetentionMinutes -gt 0) {
    $retentionSpan = [TimeSpan]::FromMinutes($RetentionMinutes)
} else {
    $retentionSpan = [TimeSpan]::FromDays($RetentionDays)
}

if ($Threads -lt 1) {
    $Threads = 1
} elseif ($Threads -gt 128) {
    $Threads = 128
}

Write-Log "START source='$SourceRoot' destination='$DestinationRoot' retention='$retentionSpan'"
Write-Log "SETTINGS threads=$Threads priority=$ProcessPriority ioRate='$IoRate' ioMaxSize='$IoMaxSize' ioThreshold='$IoThreshold' unbuffered=true"
Write-Log "PRECHECK start"

$movedCount = 0
$changedCount = 0
$deletedCount = 0

foreach ($destFile in Get-FilesSafe -Root $DestinationRoot) {
    $relative = Get-RelativePathCompat -Root $DestinationRoot -Path $destFile.FullName
    $sourcePath = Join-Path $SourceRoot $relative

    try {
        $sourceExists = Test-Path -LiteralPath $sourcePath -PathType Leaf -ErrorAction Stop
    } catch {
        Write-Log "WARN cannot test source path '$relative': $($_.Exception.Message)"
        continue
    }

    if (-not $sourceExists) {
        New-Item -ItemType Directory -Path $RunRetentionRoot -Force | Out-Null
        Move-ToRetention -Path $destFile.FullName -RelativePath $relative -RunRetentionRoot $RunRetentionRoot -Reason "deleted-from-source"
        $movedCount++
        $deletedCount++
        continue
    }

    try {
        $sourceFile = Get-Item -LiteralPath $sourcePath -Force -ErrorAction Stop
    } catch {
        Write-Log "WARN cannot read source metadata '$relative': $($_.Exception.Message)"
        continue
    }
    $timeDelta = [math]::Abs(($sourceFile.LastWriteTimeUtc - $destFile.LastWriteTimeUtc).TotalSeconds)
    if (($sourceFile.Length -ne $destFile.Length) -or ($timeDelta -gt 2)) {
        New-Item -ItemType Directory -Path $RunRetentionRoot -Force | Out-Null
        Move-ToRetention -Path $destFile.FullName -RelativePath $relative -RunRetentionRoot $RunRetentionRoot -Reason "changed-in-source"
        $movedCount++
        $changedCount++
    }
}
Write-Log "PRECHECK done movedToRetention=$movedCount changedVersions=$changedCount deletedFiles=$deletedCount"

$robocopyArgs = @(
    $SourceRoot,
    $DestinationRoot,
    "/E",
    "/COPY:DAT",
    "/DCOPY:DAT",
    "/R:2",
    "/W:5",
    "/MT:$Threads",
    "/J",
    "/XJ",
    "/FFT",
    "/XX",
    "/NP",
    "/XD",
    '$RECYCLE.BIN',
    'System Volume Information'
)

if (-not [string]::IsNullOrWhiteSpace($IoMaxSize)) {
    $robocopyArgs += "/IoMaxSize:$IoMaxSize"
}
if (-not [string]::IsNullOrWhiteSpace($IoRate)) {
    $robocopyArgs += "/IoRate:$IoRate"
}
if (-not [string]::IsNullOrWhiteSpace($IoThreshold)) {
    $robocopyArgs += "/Threshold:$IoThreshold"
}

Write-Log "ROBOCOPY start"
& robocopy @robocopyArgs /UNILOG+:$script:LogFile
$robocopyExit = $LASTEXITCODE
Write-Log "ROBOCOPY exit=$robocopyExit"
if ($robocopyExit -ge 8) {
    throw "Robocopy failed with exit code $robocopyExit. See log: $script:LogFile"
}

$dirs = Get-DirectoriesSafe -Root $DestinationRoot | Sort-Object Length -Descending
foreach ($dir in $dirs) {
    if (Test-ExcludedPath $dir) {
        continue
    }

    $relative = Get-RelativePathCompat -Root $DestinationRoot -Path $dir
    $sourceDir = Join-Path $SourceRoot $relative
    if (Test-Path -LiteralPath $sourceDir -PathType Container) {
        continue
    }

    try {
        $hasChildren = @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop | Select-Object -First 1).Count -gt 0
        if (-not $hasChildren) {
            Remove-Item -LiteralPath $dir -Force
            Write-Log "REMOVE empty orphan directory '$relative'"
        }
    } catch {
        Write-Log "WARN cannot remove directory '$relative': $($_.Exception.Message)"
    }
}

$cutoff = (Get-Date).Subtract($retentionSpan)
$removedRetentionFolders = 0
if (Test-Path -LiteralPath $RetentionRoot -PathType Container) {
    foreach ($folder in Get-ChildItem -LiteralPath $RetentionRoot -Directory -Force -ErrorAction SilentlyContinue) {
        $parsed = [datetime]::MinValue
        $ok = [datetime]::TryParseExact(
            $folder.Name,
            "yyyyMMdd-HHmmss",
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::None,
            [ref]$parsed
        )

        if ($ok -and $parsed -lt $cutoff) {
            Remove-Item -LiteralPath $folder.FullName -Recurse -Force
            $removedRetentionFolders++
            Write-Log "CLEAN retention folder '$($folder.Name)'"
        }
    }
}

$removedLogFiles = 0
if (Test-Path -LiteralPath $LogRoot -PathType Container) {
    $logs = @(Get-ChildItem -LiteralPath $LogRoot -File -Filter "MediaMirrorRetention-*.log" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending)
    $keepPaths = @($logs | Select-Object -First $LogRetentionCount | ForEach-Object { $_.FullName })
    $logCutoff = (Get-Date).AddDays(-$LogRetentionDays)

    foreach ($log in $logs) {
        if ($log.FullName.Equals($script:LogFile, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }

        $tooOld = $LogRetentionDays -ge 0 -and $log.LastWriteTime -lt $logCutoff
        $overCount = $LogRetentionCount -ge 1 -and ($keepPaths -notcontains $log.FullName)
        if ($tooOld -or $overCount) {
            Remove-Item -LiteralPath $log.FullName -Force
            $removedLogFiles++
        }
    }
}

Write-Log "DONE movedToRetention=$movedCount changedVersions=$changedCount deletedFiles=$deletedCount cleanedRetentionFolders=$removedRetentionFolders cleanedLogFiles=$removedLogFiles log='$script:LogFile'"
$script:LockStream.Close()
exit 0
