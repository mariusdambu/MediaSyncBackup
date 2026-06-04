$ErrorActionPreference = "Stop"

$paths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer",
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
)

foreach ($path in $paths) {
    $current = 0
    try {
        $current = [int](Get-ItemProperty -Path $path -Name "NoDrives" -ErrorAction Stop).NoDrives
    } catch {
        continue
    }

    $newValue = $current -band (-bnot 64)

    if ($newValue -eq 0) {
        Remove-ItemProperty -Path $path -Name "NoDrives" -ErrorAction SilentlyContinue
    } else {
        Set-ItemProperty -Path $path -Name "NoDrives" -Value $newValue
    }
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
    Action = "Show G:"
    HKLMNoDrives = $hklmNoDrives
    HKCUNoDrives = $hkcuNoDrives
    GAccessible = Test-Path -LiteralPath "G:\"
}
