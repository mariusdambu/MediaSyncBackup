# Manual de Uso

## Qué Hace Este Proyecto

MediaSyncBackup replica una unidad de Windows hacia otra:

```text
F:\  ->  G:\
```

Uso previsto:

- `F:\`: disco principal de medios.
- `G:\`: disco de backup.

Estas letras son el valor por defecto. Desde el dashboard puedes elegir otras letras sin cambiar el script principal.

El espejo activo vive directamente en `G:\`. Los archivos borrados o versiones antiguas se guardan temporalmente en:

```text
G:\_Media_Retention
```

Los logs se guardan en:

```text
G:\_Media_Sync_Logs
```

## Uso Diario

Abre el dashboard:

```text
MediaSyncDashboard.cmd
```

O usa el acceso directo del escritorio creado por:

```text
Install-MediaSyncTask.ps1
```

El dashboard permite:

- lanzar una sincronización manual
- configurar discos de origen y backup
- ver el estado de los discos origen y destino
- ver el último log
- abrir la carpeta de logs
- abrir la carpeta de retención
- limpiar retención caducada
- vaciar toda la retención manualmente
- abrir el Programador de tareas
- abrir PowerShell como administrador en la carpeta de visibilidad de unidad

## Sincronización Manual

En el dashboard, pulsa:

```text
Sincronizar ahora
```

La copia se ejecuta en un proceso de PowerShell oculto. Puedes cerrar el dashboard y seguir usando el PC. Si lo dejas abierto, refresca cada pocos segundos y muestra si la copia está iniciando, ejecutándose, terminada o con error.

## Configurar Discos

Pulsa:

```text
Configurar discos
```

Puedes elegir:

- origen
- backup/destino

Al guardar, el dashboard crea o actualiza:

```text
MediaSyncBackup.config.json
```

Opciones:

- `Guardar dashboard`: la sincronización manual usará esas letras.
- `Guardar y actualizar tarea`: también actualiza la tarea programada para que la copia automática use esas letras.

Si no existe configuración local, el proyecto usa el diseño por defecto:

```text
F:\ -> G:\
```

## Sincronización Automática

La tarea programada se llama:

```text
Media F to G Mirror With Retention
```

Está configurada para ejecutarse cuando el PC está inactivo:

- inactividad requerida: 10 minutos
- tiempo máximo esperando inactividad: 2 horas
- tiempo máximo de ejecución: 8 horas
- no se detiene al volver al teclado

Esto significa que, una vez empieza la copia, puede continuar aunque vuelvas a usar el PC.

## Perfil de Copia Suave

El perfil por defecto es conservador:

```text
Threads        : 1
Priority       : BelowNormal
Robocopy /J    : activado
IoRate         : 80M
IoMaxSize      : 8M
IoThreshold    : 64M
```

Es más lento que una copia agresiva, pero permite usar mejor el equipo durante copias grandes.

## Cómo Funciona la Retención

Antes de copiar, el script revisa los archivos del destino.

Si un archivo existe en `G:\` pero ya no existe en `F:\`, se mueve a:

```text
G:\_Media_Retention\<timestamp>\<misma-ruta-relativa>
```

Si un archivo existe en ambos discos pero ha cambiado, la versión antigua de `G:\` se mueve a retención antes de copiar la versión nueva.

La retención se limpia automáticamente tras el número de días configurado. Valor por defecto:

```text
7 días
```

## Logs

Cada ejecución escribe un log con este formato:

```text
G:\_Media_Sync_Logs\MediaMirrorRetention-YYYYMMDD-HHMMSS.log
```

El proyecto conserva:

```text
30 días / 60 logs
```

## Ocultar o Mostrar el Disco de Backup

Los scripts auxiliares están en:

```text
DriveVisibility\
```

Sirven para ocultar o mostrar el disco de backup en el Explorador de Windows usando la política `NoDrives`.

Importante:

- solo oculta la unidad en el Explorador
- no elimina la letra de unidad
- no cifra ni protege el disco
- `G:\` puede seguir abriéndose escribiendo la ruta directa

Los scripts se han renombrado para hablar de disco de backup, pero por dentro siguen preparados para `G:`. Si tu backup usa otra letra, lee:

```text
DriveVisibility\README.md
```

Uso recomendado desde PowerShell como administrador:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\HideBackupDrive.ps1
.\ShowBackupDrive.ps1
```
