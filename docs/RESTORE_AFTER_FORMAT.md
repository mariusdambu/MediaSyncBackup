# Restaurar Tras Formatear Windows

Usa esta guía cuando hayas reinstalado Windows y necesites recuperar la tarea programada y el dashboard.

## Requisitos

- Windows PowerShell 5.1.
- `robocopy`, incluido en Windows.
- La carpeta del proyecto en una ubicación estable, por ejemplo:

  ```text
  F:\Aplicatii\MediaSyncBackup
  ```

- Las unidades montadas con las letras esperadas:

  ```text
  F:\ = origen / media
  G:\ = backup
  ```

## Paso 1: Comprobar Letras de Unidad

Abre PowerShell y ejecuta:

```powershell
Get-Volume | Sort-Object DriveLetter | Format-Table DriveLetter,FileSystemLabel,FileSystem,SizeRemaining,Size -AutoSize
```

Si las letras son distintas, corrígelas desde Administración de discos antes de reinstalar la tarea.

## Paso 2: Recrear la Tarea

Abre:

```text
F:\Aplicatii\MediaSyncBackup
```

Ejecuta:

```text
Install-MediaSyncTask.cmd
```

O desde PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1
```

El instalador crea:

- tarea programada: `Media F to G Mirror With Retention`
- acceso directo: `Media Sync Dashboard`

## Paso 3: Verificar la Tarea

Abre el Programador de tareas y revisa:

```text
Biblioteca del Programador de tareas\Media F to G Mirror With Retention
```

Acción esperada:

```text
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "...MediaMirrorRetention.ps1" ...
```

Comportamiento esperado:

- activador: inactividad
- inactividad requerida: 10 minutos
- espera máxima: 2 horas
- ejecución máxima: 8 horas
- instancias múltiples: ignorar nueva instancia

## Paso 4: Prueba Manual Segura

Abre el dashboard y pulsa:

```text
Sincronizar ahora
```

Si el backup ya está al día, debería terminar rápido y crear un log nuevo en:

```text
G:\_Media_Sync_Logs
```

## Notas Sobre Execution Policy

Si Windows bloquea los scripts después de copiarlos desde otro disco o descargarlos de GitHub, usa un bypass solo para esa ventana:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Si los archivos están marcados como descargados de internet:

```powershell
Get-ChildItem -LiteralPath . -Recurse -File | Unblock-File
```

Esto quita la marca local de bloqueo. No debilita la política de ejecución global del equipo.
