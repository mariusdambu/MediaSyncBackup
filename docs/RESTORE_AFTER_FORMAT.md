# Restaurar Tras Formatear Windows

Usa esta guía cuando hayas reinstalado Windows y necesites recuperar la tarea programada y el dashboard.

## Requisitos

- Windows PowerShell 5.1.
- `robocopy`, incluido en Windows.
- La carpeta del proyecto en una ubicación estable. Puede estar en cualquier disco o carpeta, por ejemplo:

  ```text
  D:\Herramientas\MediaSyncBackup
  F:\Aplicatii\MediaSyncBackup
  C:\Users\<usuario>\Documents\MediaSyncBackup
  ```

  Lo importante es ejecutar el instalador desde la carpeta real donde estén `MediaMirrorRetention.ps1`, `MediaSyncDashboard.ps1` e `Install-MediaSyncTask.ps1`.

- Las unidades montadas con las letras esperadas:

  ```text
  F:\ = origen / media
  G:\ = backup
  ```

  Si usas otras letras, puedes guardarlas desde el dashboard o crear `MediaSyncBackup.config.json` usando `MediaSyncBackup.config.example.json` como plantilla.

## Paso 1: Comprobar Letras de Unidad

Abre PowerShell y ejecuta:

```powershell
Get-Volume | Sort-Object DriveLetter | Format-Table DriveLetter,FileSystemLabel,FileSystem,SizeRemaining,Size -AutoSize
```

Si quieres mantener el diseño por defecto, corrige las letras desde Administración de discos antes de reinstalar la tarea.

Si prefieres mantener letras distintas a `F:\` y `G:\`, abre el dashboard después de instalar y usa:

```text
Configurar discos
```

Después elige `Guardar y actualizar tarea` para que la copia automática use esas letras.

## Paso 2: Abrir la Carpeta del Proyecto

Abre la carpeta donde tengas el proyecto. Ejemplos:

```text
D:\Herramientas\MediaSyncBackup
F:\Aplicatii\MediaSyncBackup
```

El flujo es portátil: la tarea programada quedará apuntando a la carpeta desde la que ejecutes el instalador. Si más adelante mueves la carpeta, vuelve a ejecutar el instalador desde la nueva ruta.

## Paso 3: Recrear la Tarea

Ejecuta:

```text
Install-MediaSyncTask.cmd
```

O desde PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1
```

Si ya existe `MediaSyncBackup.config.json`, el instalador usa esa configuración salvo que le pases parámetros manuales:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1 -SourceRoot D:\ -DestinationRoot H:\
```

El instalador crea:

- tarea programada: `Media F to G Mirror With Retention`
- acceso directo: `Media Sync Dashboard`

## Paso 4: Verificar la Tarea

Abre el Programador de tareas y revisa:

```text
Biblioteca del Programador de tareas\Media F to G Mirror With Retention
```

Acción esperada:

```text
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "...MediaMirrorRetention.ps1" ...
```

La ruta completa del `-File` debe apuntar a la carpeta real desde la que ejecutaste `Install-MediaSyncTask.ps1`.

Comportamiento esperado:

- activador: inactividad
- inactividad requerida: 10 minutos
- espera máxima: 2 horas
- ejecución máxima: 8 horas
- instancias múltiples: ignorar nueva instancia

## Paso 5: Prueba Manual Segura

Abre el dashboard y pulsa:

```text
Sincronizar ahora
```

Si el backup ya está al día, debería terminar rápido y crear un log nuevo en la carpeta de logs del destino. Por defecto:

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
