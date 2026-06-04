# Decisiones de Diseño

## Por qué no usar RAID 1 para este caso

El objetivo del proyecto es tener una copia recuperable y sencilla de revisar. Un RAID 1 protege frente a la rotura de un disco, pero replica al instante borrados accidentales, corrupción lógica y cambios no deseados.

MediaSyncBackup prefiere:

- disco `F:` como origen normal
- disco `G:` como backup normal
- retención temporal de borrados y versiones antiguas

Esto permite recuperar archivos durante varios días sin depender de una matriz RAID.

## Por qué usar espejo con retención

El backup activo en `G:\` queda fácil de entender:

```text
G:\Peliculas\...
G:\Series\...
G:\_Media_Retention\...
G:\_Media_Sync_Logs\...
```

Si hay un desastre, no hace falta investigar una base de datos ni montar un sistema raro. Se entra al disco y se copian los datos.

## Por qué ejecutar con powershell.exe

El proyecto usa Windows PowerShell 5.1 (`powershell.exe`) porque viene incluido en Windows y es más estable para este escenario que depender de PowerShell 7 (`pwsh.exe`).

Esto evita sorpresas después de formatear Windows.

## Por qué ocultar el disco de backup no es seguridad

Los scripts de `DriveVisibility` solo modifican la política `NoDrives` para ocultar una letra en el Explorador. Vienen preparados para `G:` porque ese es el destino por defecto.

Esto ayuda contra borrados accidentales por usuarios domésticos, pero no es protección real:

- `G:\` puede abrirse escribiendo la ruta directa.
- Un usuario avanzado puede revertirlo.
- No protege frente a malware.
- No cifra datos.

Se mantiene porque es práctico y fácil de deshacer.

## Por qué el perfil de copia es suave

La primera copia puede mover terabytes. Si `robocopy` usa muchos hilos o copia sin límite, puede hacer que el PC sea incómodo para jugar, navegar o trabajar.

Por eso el perfil por defecto prioriza convivencia:

- 1 hilo
- prioridad `BelowNormal`
- `/J` para archivos grandes
- límite de I/O `80M/s`

El objetivo no es ganar un benchmark. El objetivo es que el backup pueda correr sin comerse el PC entero.

## Por qué la tarea usa inactividad

En una casa, el PC no siempre está encendido a la misma hora. Una tarea fija a las 03:00 puede no ejecutarse nunca si el equipo está apagado.

La tarea se lanza cuando Windows detecta inactividad. Una vez empieza, no se corta al volver al teclado:

```text
StopOnIdleEnd = false
```

Así puede terminar copias largas aunque vuelvas a usar el PC.
