# CHANGELOG · VETA

| Fecha | Tipo | Entrada |
|---|---|---|
| 2026-12-22 | Hecho | Panel de pozo sin solape (columnas en `GridContainer`) y a 5 Hz como la ficha; test de layout visto fallar antes del arreglo; suite 373/0 verificada; G09 vuelve a `verificado`. Escrito con Haiku. |
| 2026-12-21 | Hecho | `357f1ee` ficha de selección y obra visible (Pozo 8 s, Repetidora 5 s, Refinería 10 s, Solar 6 s); suite 343/0 verificada; 7 llamadas de tests de economía pasan `instant_build` porque asumían estructura instantánea. |
| 2026-12-21 | Hecho | `eec6bc6` destinos de grupo en retícula hexagonal con asignación sin cruces (húngaro hasta 48, voraz + reparación por pares arriba); causa real: asignación por índice, no la separación; suite 275/0. |
| 2026-12-21 | Decisión | Se descartan RVO y la separación predictiva: RVO no asienta y duplica la latencia; la predictiva empeoró las rachas. Se mantiene la rejilla de `592f68b`. |
| 2026-12-21 | Decisión | Sonnet para tramos A-retry y B, luego vuelta a Haiku: Sonnet costó el doble de cuota. |
| 2026-12 | Hecho | E8 completo (panel de pozo, bench, red por equipo, guarda del runner contra falso verde) y E9 documentado (`6d96325`). |
