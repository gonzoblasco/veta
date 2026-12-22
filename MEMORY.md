# MEMORY · VETA

## Resumen
RTS 3D en Godot 4.7.2 (GDScript, sin plugins ni assets externos). Se avanza por slices: docs commit antes del feat commit; nada se marca hecho sin test, captura o medición.

## Stack
Godot 4.7.2; tests headless en `tests/run_tests.tscn`; bench en `scenes/bench.tscn` (necesita ventana).

## Decisiones vigentes
- Separación de unidades por rejilla espacial (2 m) con mínimo 0,85×(r1+r2); sin RVO ni cuerpos físicos, porque RVO no asienta y duplica la latencia.
- Destinos de grupo en retícula hexagonal asignados sin cruces (`selection.gd`): el solape venía de la asignación por índice.
- Las estructuras pagadas tardan en construirse (8/5/10/6 s); Forja y bases iniciales nacen construidas; los tests usan `instant_build`.
- Red de extracción por equipo (`s.team != drill.team` se ignora).
- Las cifras del GDD son medidas, no afirmadas; `docs/GDD.md` no se toca sin avisar.

## Convenciones
- Commits en inglés, `feat(#eN): ...`, rutas explícitas, índice revisado con `git diff --cached --name-only`.
- Bench: no sobrescribir `docs/medidas/e8-*`; guardar como `e9-*`.

## Trampas conocidas
- `--quit-after` en el runner da falso verde; el runner sale con código 2 si no llega a SUMMARY.
- Dos tests de ajustes fallan dentro del sandbox (escriben `user://`): correr sin sandbox.
- El bench por defecto sobrescribe `docs/medidas/e8-*`; restaurar con `git checkout`.
