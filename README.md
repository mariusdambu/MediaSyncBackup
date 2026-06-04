# MediaSyncBackup

MediaSyncBackup es una herramienta sencilla para Windows que replica un disco de medios a otro disco de backup, manteniendo durante unos días los archivos borrados o modificados.

Diseño por defecto:

```text
F:\  ->  G:\
```

Está pensado para un PC doméstico donde `F:` es el disco principal de medios y `G:` es el disco de respaldo. Ese flujo sigue siendo el predeterminado, pero el dashboard permite elegir otras letras y guardar la configuración local. Usa `robocopy`, Windows PowerShell, un dashboard WinForms y una tarea programada que se ejecuta cuando el equipo está inactivo.

## Funciones

- Replica `F:\` hacia `G:\`.
- Guarda archivos borrados o versiones antiguas en `G:\_Media_Retention`.
- Guarda logs en `G:\_Media_Sync_Logs`.
- Ejecuta las copias en segundo plano con `powershell.exe`, sin ventanas visibles.
- Incluye un dashboard para lanzar la copia, elegir discos, revisar logs, abrir carpetas y limpiar retención.
- Usa un perfil de copia suave para poder seguir usando el PC:
  - 1 hilo de `robocopy`.
  - prioridad de proceso `BelowNormal`.
  - copia sin buffer con `/J`.
  - límite de I/O `80M/s` para archivos grandes.
- Incluye instalador para recrear la tarea programada tras formatear Windows.
- Incluye scripts opcionales para ocultar o mostrar el disco de backup en el Explorador de Windows. Vienen preparados para `G:` y pueden editarse manualmente si se usa otra letra.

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

5. Si quieres usar otras letras, pulsa:

   ```text
   Configurar discos
   ```

   Puedes guardar solo el dashboard o guardar y actualizar la tarea programada para que la copia automática use las mismas letras.

La configuración local se guarda en:

```text
MediaSyncBackup.config.json
```

Ese archivo no se sube a Git porque cada equipo puede usar letras distintas. El ejemplo versionado es:

```text
MediaSyncBackup.config.example.json
```

## Documentación

- [Manual de uso](docs/USAGE.md)
- [Restaurar tras formatear Windows](docs/RESTORE_AFTER_FORMAT.md)
- [Notas técnicas](docs/TECHNICAL_NOTES.md)
- [Solución de problemas](docs/TROUBLESHOOTING.md)
- [Decisiones de diseño](docs/DESIGN_DECISIONS.md)

## Aviso Importante

Esto es un espejo con retención, no una estrategia completa de recuperación ante desastres.

- Si borras un archivo de `F:\`, se aparta del espejo activo de `G:\` y se conserva temporalmente en `_Media_Retention`.
- Si modificas un archivo de `F:\`, la versión antigua que había en `G:\` se mueve a retención antes de copiar la nueva.
- Si ambos discos están dentro del mismo PC, no hay protección contra robo, incendio, daño eléctrico o todos los escenarios de ransomware.
- Para datos realmente críticos conviene mantener otra copia independiente.

## Licencia

MIT. Consulta [LICENSE](LICENSE).
