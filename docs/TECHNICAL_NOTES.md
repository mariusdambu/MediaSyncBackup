# Notas Técnicas

## Script Principal

```text
MediaMirrorRetention.ps1
```

Parámetros por defecto:

```powershell
SourceRoot       = F:\
DestinationRoot  = G:\
RetentionDays    = 7
Threads          = 1
IoRate           = 80M
IoMaxSize        = 8M
IoThreshold      = 64M
ProcessPriority  = BelowNormal
LogRetentionDays = 30
LogRetentionCount= 60
```

## Flujo de Sincronización

1. Normaliza rutas de origen y destino.
2. Valida que origen y destino existen y no son la misma ruta.
3. Obtiene un bloqueo mediante archivo temporal.
4. Crea carpetas de retención y logs bajo el destino.
5. Revisa archivos del destino:
   - si ya no existen en origen, se mueven a retención
   - si han cambiado, la versión antigua del destino se mueve a retención
6. Ejecuta `robocopy`.
7. Elimina directorios huérfanos vacíos.
8. Limpia carpetas antiguas de retención.
9. Limpia logs antiguos.
10. Escribe `DONE` en el log.

## Bloqueo

El script usa un handle exclusivo sobre un archivo de bloqueo:

```text
%TEMP%\MediaMirrorRetention-<hash>.lock
```

El archivo puede quedarse en disco tras una ejecución. Es normal. Lo importante es el handle exclusivo mientras el script está activo, no la mera existencia del archivo.

## Rutas Excluidas del Destino

Estas rutas se ignoran durante la revisión de retención:

```text
G:\_Media_Retention
G:\_Media_Sync_Logs
G:\$RECYCLE.BIN
G:\System Volume Information
```

`robocopy` también excluye:

```text
$RECYCLE.BIN
System Volume Information
```

## Detección de Cambios

El proyecto detecta cambios usando metadatos:

- tamaño de archivo
- fecha de modificación UTC
- tolerancia de 2 segundos, coherente con `/FFT`

No calcula hashes del contenido porque eso haría muy pesada la revisión en discos grandes con terabytes de medios.

Consecuencia práctica: si un archivo cambia de contenido, mantiene exactamente el mismo tamaño y conserva una fecha de modificación casi idéntica, puede no detectarse como cambio. En uso normal con archivos de medios esto no suele ser un problema, pero es importante conocer la limitación.

## Perfil Robocopy

Opciones actuales por defecto:

```text
/E
/COPY:DAT
/DCOPY:DAT
/R:2
/W:5
/MT:1
/J
/XJ
/FFT
/XX
/NP
/IoMaxSize:8M
/IoRate:80M
/Threshold:64M
/UNILOG+:<log-file>
```

Notas:

- `/XX` evita que `robocopy` borre extras directamente. La retención la gestiona antes el script.
- `/J` usa I/O sin buffer, útil para archivos muy grandes.
- `/IoRate` reduce presión sobre el sistema durante copias grandes.
- `/MT:1` favorece una copia secuencial predecible y más amable con HDD.

## Dashboard

```text
MediaSyncDashboard.ps1
```

El dashboard es una interfaz WinForms. Lanza sincronizaciones con:

```text
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden
```

Refresca periódicamente y lee el último log para mostrar si la copia está iniciando, ejecutándose, terminada o con error.

Puede leer y escribir una configuración local:

```text
MediaSyncBackup.config.json
```

Ese archivo permite cambiar `SourceRoot` y `DestinationRoot` sin modificar scripts. No debe subirse a Git porque depende de las letras de cada equipo. El ejemplo versionado es:

```text
MediaSyncBackup.config.example.json
```

Si no existe configuración local, el dashboard usa los valores por defecto `F:\` y `G:\`.

## Instalador de Tarea Programada

```text
Install-MediaSyncTask.ps1
```

El instalador crea la tarea mediante XML para conservar correctamente el activador por inactividad.

También crea un acceso directo en el escritorio para el dashboard.

La tarea apunta a la carpeta desde la que se ejecuta el instalador. Esto permite mover o restaurar el kit después de formatear Windows.

Si existe `MediaSyncBackup.config.json`, el instalador usa sus valores salvo que se pasen parámetros explícitos como `-SourceRoot` o `-DestinationRoot`.
