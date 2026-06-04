# MediaSyncBackup

MediaSyncBackup es una herramienta sencilla para Windows que replica un disco de medios a otro disco de backup, manteniendo durante unos días los archivos borrados o modificados.

Está pensada para un PC doméstico donde quieres una copia fácil de entender y restaurar: un disco origen, un disco de backup, una carpeta de retención y logs claros.

Diseño por defecto:

```text
F:\  ->  G:\
```

Ese flujo sigue siendo el predeterminado, pero no es obligatorio. Desde el dashboard puedes elegir otras letras y guardar una configuración local para que la copia manual y la tarea programada usen esos discos.

## Funciones

- Replica una unidad origen hacia una unidad de backup. Por defecto: `F:\` hacia `G:\`.
- Permite configurar origen y destino desde el dashboard.
- Guarda la configuración local en `MediaSyncBackup.config.json`.
- Incluye `MediaSyncBackup.config.example.json` como plantilla versionada.
- Guarda archivos borrados o versiones antiguas en `<backup>:\_Media_Retention`.
- Guarda logs en `<backup>:\_Media_Sync_Logs`.
- Ejecuta las copias en segundo plano con `powershell.exe`, sin ventanas visibles.
- Incluye un dashboard para lanzar la copia, elegir discos, revisar logs, abrir carpetas y limpiar retención.
- Usa un perfil de copia suave para poder seguir usando el PC:
  - 1 hilo de `robocopy`.
  - prioridad de proceso `BelowNormal`.
  - copia sin buffer con `/J`.
  - límite de I/O `80M/s` para archivos grandes.
- Incluye instalador para crear o recrear la tarea programada tras formatear Windows.
- La tarea programada se ejecuta cuando el PC está inactivo.
- Incluye scripts opcionales para ocultar o mostrar el disco de backup en el Explorador de Windows. Vienen preparados para `G:` y pueden editarse manualmente si se usa otra letra.

## Requisitos

- Windows.
- Windows PowerShell 5.1 (`powershell.exe`), incluido en Windows.
- `robocopy`, incluido en Windows.
- Dos unidades distintas: una de origen y otra de backup.

## Inicio Rápido

1. Coloca esta carpeta en una ruta estable. Por ejemplo:

   ```text
   F:\Aplicatii\MediaSyncBackup
   ```

   La ruta no es obligatoria. La tarea programada queda apuntando a la carpeta desde la que ejecutes el instalador.

2. Comprueba que las unidades tienen las letras esperadas:

   ```text
   F:\ = origen / media
   G:\ = backup
   ```

3. Ejecuta:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1
   ```

   O haz doble clic en:

   ```text
   Install-MediaSyncTask.cmd
   ```

4. Abre `Media Sync Dashboard` desde el acceso directo creado en el escritorio.

## Usar Otras Letras

El dashboard incluye:

```text
Configurar discos
```

Desde ahí puedes elegir:

- origen
- backup/destino

Hay dos opciones:

- `Guardar dashboard`: la copia manual usará las letras elegidas.
- `Guardar y actualizar tarea`: también actualiza la tarea programada para que la copia automática use esas letras.

La configuración local se guarda en:

```text
MediaSyncBackup.config.json
```

Ese archivo no se sube a Git porque cada equipo puede usar letras distintas. El ejemplo versionado es:

```text
MediaSyncBackup.config.example.json
```

También puedes instalar la tarea con parámetros:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1 -SourceRoot D:\ -DestinationRoot H:\
```

## Tarea Programada

La tarea se llama:

```text
Media F to G Mirror With Retention
```

El nombre se mantiene por compatibilidad con el flujo original, aunque configures otras letras.

Comportamiento:

- se lanza cuando Windows detecta inactividad
- espera hasta 2 horas a que el PC quede inactivo
- puede ejecutarse hasta 8 horas
- no se detiene si vuelves al teclado
- ignora nuevas instancias si ya hay una copia en marcha

Si mueves la carpeta del proyecto, vuelve a ejecutar el instalador desde la nueva ruta. La tarea apunta a la carpeta desde la que instalaste.

## Retención

Antes de copiar, el script revisa el destino:

- si un archivo existe en el backup pero ya no existe en el origen, lo mueve a `_Media_Retention`
- si un archivo existe en ambos discos pero cambió, mueve la versión antigua del backup a `_Media_Retention`
- después ejecuta `robocopy`

Retención por defecto:

```text
7 días
```

## Visibilidad del Disco de Backup

La carpeta `DriveVisibility` incluye:

```text
HideBackupDrive.ps1
ShowBackupDrive.ps1
```

Estos scripts solo ocultan o muestran la unidad en el Explorador de Windows mediante `NoDrives`. No cifran, no protegen contra malware y no eliminan la letra de unidad.

Importante: aunque los nombres ya no incluyen la letra, los scripts vienen preparados para `G:`. Si tu backup usa otra letra, lee:

```text
DriveVisibility\README.md
```

Ahí se explica qué valor cambiar en la máscara `NoDrives`.

## Detección de Cambios

MediaSyncBackup detecta cambios usando metadatos:

- tamaño del archivo
- fecha de modificación UTC
- tolerancia de 2 segundos, coherente con `/FFT`

No calcula hashes de contenido porque eso haría muy pesada la revisión en discos grandes. En uso normal con archivos de medios es una decisión práctica, pero conviene conocer la limitación.

## Documentación

- [Manual de uso](docs/USAGE.md)
- [Restaurar tras formatear Windows](docs/RESTORE_AFTER_FORMAT.md)
- [Notas técnicas](docs/TECHNICAL_NOTES.md)
- [Solución de problemas](docs/TROUBLESHOOTING.md)
- [Decisiones de diseño](docs/DESIGN_DECISIONS.md)

## Aviso Importante

Esto es un espejo con retención, no una estrategia completa de recuperación ante desastres.

- Si borras un archivo del origen, se aparta del espejo activo del backup y se conserva temporalmente en `_Media_Retention`.
- Si modificas un archivo del origen, la versión antigua que había en el backup se mueve a retención antes de copiar la nueva.
- Si ambos discos están dentro del mismo PC, no hay protección contra robo, incendio, daño eléctrico o todos los escenarios de ransomware.
- Para datos realmente críticos conviene mantener otra copia independiente.

## Licencia

MIT. Consulta [LICENSE](LICENSE).
