# Contribuir

Este proyecto está pensado para ser pequeño, práctico y fácil de restaurar después de formatear Windows.

Antes de proponer cambios:

- Mantén compatibilidad con Windows PowerShell 5.1.
- Evita dependencias externas si no son imprescindibles.
- Conserva el comportamiento sencillo de `F:\` hacia `G:\`.
- Documenta cualquier cambio que afecte a la tarea programada, retención o restauración.

Para probar cambios básicos sin tocar los discos reales, usa carpetas temporales:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
New-Item -ItemType Directory -Force .\test-source, .\test-dest
"demo" | Set-Content .\test-source\demo.txt
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\MediaMirrorRetention.ps1 -SourceRoot .\test-source -DestinationRoot .\test-dest -RetentionDays 1 -IoRate ""
```

Si el cambio toca el dashboard, comprueba que abre, que lanza la copia oculta y que puede leer el último log.
