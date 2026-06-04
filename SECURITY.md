# Seguridad

MediaSyncBackup no cifra datos ni pretende sustituir una estrategia completa de copias de seguridad.

## Alcance

El proyecto ayuda a reducir riesgo de:

- borrados accidentales
- cambios no deseados
- pérdida de un disco si el otro sigue sano

No protege por sí solo contra:

- robo del PC
- incendio o daño eléctrico
- ransomware avanzado
- acceso físico de un usuario con permisos

## Recomendaciones

- Mantén otra copia independiente para datos críticos.
- Revisa periódicamente que la carpeta `_Media_Sync_Logs` del disco de backup recibe logs nuevos.
- No ejecutes la copia si las letras de origen y destino no son las esperadas.
- No publiques logs si contienen nombres de carpetas o archivos privados.

## Reportar problemas

Si publicas este proyecto en GitHub, usa issues para reportar problemas reproducibles e incluye:

- versión de Windows
- ruta origen y destino usada
- último log relevante sin datos privados
- pasos para reproducir el fallo
