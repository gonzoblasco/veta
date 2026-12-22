# HANDOFF · VETA

Última actualización: 2026-12-22

## Estado actual
- E9 (legibilidad y colisión) completo en `main`, sin pushear: docs `6d96325`, separación por rejilla `592f68b`, destinos en retícula hexagonal `eec6bc6`, ficha de selección y obra visible `357f1ee`, panel de pozo sin solape `07a0e07`.
- Suite headless: **373 passed, 0 failed** (verificada por mí tras el último commit). Comando: `timeout 180 godot --headless --path . --scene res://tests/run_tests.tscn`, SIN `--quit-after` y fuera del sandbox (dos tests escriben `user://`).
- Bench N=200 sin vsync: p1 ≈ 59–66 (mediana 64,3). El GDD pide p1 ≥ 60: no se cumple de forma consistente (G16 `no cumple`).
- Árbol con solo 9 archivos sin seguimiento: `docs/medidas/e9-bench-spread-*` (intento descartado).

## Pendientes abiertos
1. **Docs históricos con la cadencia vieja:** `docs/E8-READABLE-DRILL-BASELINE.md` dice «2 Hz» y `e9-card-structure.png` muestra el solape ya arreglado. Próximo paso: dejarlos como historia o anotarlo.
2. **Margen fino del tramo A fuera de los tests:** 100 unidades dispersas desde todos lados dieron peor racha de 24 / 31 / 34 frames (límite 30) en 3 semillas. Próximo paso: decidir si se agrega como test o se acepta.
3. **No probado en E9:** grupos mixtos (tanque + explorador), destinos recortados por el navmesh, ficha de Refinería/Repetidora/Solar en captura, varias obras a la vez (sufijo `(+N)`), estructura enemiga, otras resoluciones, audio real, partida completa.
4. **Resumir en el informe E9** los experimentos descartados (RVO, reparto por radio) y decidir si los `e9-bench-spread-*` se commitean o se borran con `trash`. `docs/E9-LEGIBILIDAD-Y-COLISION.md` aún dice «256 tests previos».
5. **Cuota:** próximos agentes en **Haiku** (Sonnet costó el doble). Usar Sonnet solo si algo se traba y Gonzo lo autoriza.
6. **E10 (restos/chatarra):** no empezado. No arrancar sin confirmación de Gonzo.
7. **Push:** nada pusheado. Requiere el OK explícito de Gonzo.

## Por confirmar
- Riesgo sin medir: `app.gd` al reiniciar libera el main viejo y crea otro en el mismo World3D (mapa de navegación compartido).
- Anomalía de vsync del bench (cadencia del bucle principal, no frames presentados) y dispersión del p1 entre corridas.
- Red por equipo no probada en partida real; no existe hook de audio de órdenes.
- `docs/medidas/e9-bench-avoidance-*` ya no aparecen como pendientes: no verifiqué si están en un commit o se borraron.

## Historial de sesiones
- 2026-12-22: panel de pozo sin solape y a 5 Hz (Haiku).
- 2026-12-21: tramo A (destinos en retícula, Sonnet) y tramo B (ficha y obra, Sonnet) de E9 cerrados y commiteados; sesión guardada.
- 2026-12 (previa): E8 completo y E9 documentado; tramo A de separación con rejilla (Haiku).
