$ErrorActionPreference = "Stop"

$paths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer",
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
)

foreach ($path in $paths) {
    New-Item -Path $path -Force | Out-Null

    $current = 0
    try {
        $current = [int](Get-ItemProperty -Path $path -Name "NoDrives" -ErrorAction Stop).NoDrives
    } catch {
        $current = 0
    }

    $newValue = $current -bor 64
    New-ItemProperty -Path $path -Name "NoDrives" -PropertyType DWord -Value $newValue -Force | Out-Null
}

Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Process explorer.exe

$hklmNoDrives = 0
try {
    $hklmNoDrives = (Get-ItemProperty -Path $paths[0] -Name "NoDrives" -ErrorAction Stop).NoDrives
} catch {
    $hklmNoDrives = 0
}

$hkcuNoDrives = 0
try {
    $hkcuNoDrives = (Get-ItemProperty -Path $paths[1] -Name "NoDrives" -ErrorAction Stop).NoDrives
} catch {
    $hkcuNoDrives = 0
}

[pscustomobject]@{
    Action = "Hide G:"
    HKLMNoDrives = $hklmNoDrives
    HKCUNoDrives = $hkcuNoDrives
    GAccessible = Test-Path -LiteralPath "G:\"
}
