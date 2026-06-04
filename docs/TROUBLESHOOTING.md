# Solución de Problemas

## PowerShell bloquea los scripts

Si Windows muestra un error relacionado con `RemoteSigned`, `ExecutionPolicy` o scripts bloqueados, abre PowerShell dentro de la carpeta del proyecto y usa:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Después ejecuta el script que necesites. Este cambio solo afecta a esa ventana de PowerShell.

Si los archivos vienen descargados de internet o copiados desde otra ubicación y Windows los marca como bloqueados:

```powershell
Get-ChildItem -LiteralPath . -Recurse -File | Unblock-File
```

## La tarea programada no aparece

El instalador crea la tarea en:

```text
Biblioteca del Programador de tareas
```

Nombre:

```text
Media F to G Mirror With Retention
```

Si no aparece, ejecuta el instalador desde la carpeta del proyecto:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-MediaSyncTask.ps1
```

Si sigue fallando, abre PowerShell como administrador y repite el comando.

## La copia no empieza automáticamente

La tarea está configurada para ejecutarse cuando el PC está inactivo, no a una hora fija.

Condiciones esperadas:

- El equipo debe estar encendido.
- Debe estar inactivo unos 10 minutos.
- La tarea espera hasta 2 horas a que se cumpla la condición de inactividad.
- Si ya hay una copia en curso, no abre otra instancia.

Para probar sin esperar, usa el dashboard y pulsa `Sincronizar ahora`.

## La copia consume demasiado el PC

El perfil actual ya está limitado para ser suave:

```text
1 hilo
prioridad BelowNormal
/J
/IoRate:80M
```

Si el PC sigue pesado durante una copia enorme, baja el límite de I/O al ejecutar el script:

```powershell
.\MediaMirrorRetention.ps1 -IoRate 40M
```

También puedes dejar que termine la primera copia grande. Las siguientes ejecuciones deberían ser mucho más cortas si solo hay cambios pequeños.

## El dashboard dice que está ejecutando pero no veo ventana

Es normal. El script se lanza oculto para que las copias largas no molesten.

Para revisar actividad:

- mira el estado en el dashboard
- abre el último log
- revisa actividad de disco en el Administrador de tareas

Los logs están en:

```text
G:\_Media_Sync_Logs
```

## El disco G no aparece en el Explorador

Si has usado el helper para ocultar `G:`, la letra puede seguir accesible aunque no aparezca en el Explorador.

Prueba en Ejecutar o en la barra de dirección:

```text
G:\
```

Para volver a mostrarla, abre PowerShell como administrador en la carpeta `DriveVisibility` de tu proyecto y ejecuta:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\ShowBackupDrive.ps1
```

Después cierra sesión o reinicia el Explorador si Windows no refresca la vista.

Nota: los scripts de visibilidad vienen preparados para `G:`. Si tu disco de backup usa otra letra, revisa `DriveVisibility\README.md` antes de ejecutarlos.

## F o G cambiaron de letra

No ejecutes la copia hasta corregirlo.

Comprueba letras:

```powershell
Get-Volume | Sort-Object DriveLetter | Format-Table DriveLetter,FileSystemLabel,FileSystem,SizeRemaining,Size -AutoSize
```

Corrige las letras desde Administración de discos y vuelve a lanzar el dashboard o la tarea.

## Hay una carpeta de retención muy grande

La retención conserva archivos borrados o versiones antiguas durante 7 días por defecto.

Ruta:

```text
G:\_Media_Retention
```

Si necesitas liberar espacio antes de que pasen 7 días, usa el botón del dashboard para vaciar retención manualmente. Hazlo solo cuando estés seguro de que no necesitas recuperar nada de ahí.

## Robocopy devuelve código distinto de 0

En `robocopy`, algunos códigos distintos de 0 no significan error grave. El script interpreta como aceptables los códigos habituales de copia correcta o con cambios.

Si hay un error real, revisa el último log en:

```text
G:\_Media_Sync_Logs
```

Busca líneas con errores de acceso, rutas no encontradas, disco lleno o permisos insuficientes.
