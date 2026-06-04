# Scripts de Visibilidad del Disco de Backup

Estos scripts sirven para ocultar o mostrar el disco de backup en el Explorador de Windows.

Archivos:

```text
HideBackupDrive.ps1
ShowBackupDrive.ps1
```

## Importante

Aunque los nombres ya no incluyen la letra, estos scripts vienen preparados para `G:`.

No cambian la letra de unidad, no cifran datos y no son una medida de seguridad fuerte. Solo modifican la politica `NoDrives` para ocultar la unidad en el Explorador.

`G:\` puede seguir abriendose escribiendo la ruta directamente.

## Uso

Abre PowerShell como administrador dentro de esta carpeta:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\HideBackupDrive.ps1
```

Para volver a mostrar el disco:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\ShowBackupDrive.ps1
```

## Cambiar la Letra Manualmente

Si tu disco de backup no es `G:`, hay que editar los dos scripts:

```text
HideBackupDrive.ps1
ShowBackupDrive.ps1
```

Hay dos tipos de líneas dentro de los scripts.

## 1. Líneas que sí cambian el comportamiento

Estas son las importantes. Son las que indican a Windows qué letra ocultar o mostrar.

En `HideBackupDrive.ps1`, busca:

```powershell
$newValue = $current -bor 64
```

En `ShowBackupDrive.ps1`, busca:

```powershell
$newValue = $current -band (-bnot 64)
```

El número `64` es la máscara de `G:` en `NoDrives`.

Tabla rápida:

```text
F: = 32
G: = 64
H: = 128
I: = 256
J: = 512
K: = 1024
L: = 2048
M: = 4096
```

Ejemplo: si tu disco de backup es `H:`, cambia:

```powershell
$newValue = $current -bor 64
```

por:

```powershell
$newValue = $current -bor 128
```

Y cambia:

```powershell
$newValue = $current -band (-bnot 64)
```

por:

```powershell
$newValue = $current -band (-bnot 128)
```

## 2. Líneas que solo son informativas

Al final de los scripts verás líneas como estas:

```powershell
Action = "Hide G:"
GAccessible = Test-Path -LiteralPath "G:\"
```

Estas líneas no son las que ocultan la unidad. Solo muestran información al terminar el script.

Si quieres que el mensaje final también sea coherente, puedes cambiarlas. Por ejemplo, para `H:`:

```powershell
Action = "Hide H:"
HAccessible = Test-Path -LiteralPath "H:\"
```

En el script de mostrar sería igual:

```powershell
Action = "Show H:"
HAccessible = Test-Path -LiteralPath "H:\"
```

Resumen: para que funcione, lo imprescindible es cambiar la máscara numérica en las líneas `$newValue`. Cambiar `Action` y `GAccessible` solo mejora el texto que ves al final.
