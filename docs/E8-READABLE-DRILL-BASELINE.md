# E8 — Pozo legible y línea base medida

Objetivo: cerrar dos pilares del GDD que hoy no tienen ni código ni medición — “la reserva se ve” y “respuesta inmediata” — y empezar a llenar `docs/GDD-ITEMS.md` con evidencia real. Sin tocar navegación, niebla, audio ni la IA enemiga.

Por qué este slice y no chatarra/restos: la chatarra (G05, G11, G14) es el corazón diferencial del GDD pero es un slice grande y su criterio (“financia el 30% de la siguiente ola”) necesita una línea base de economía medida antes de afinarse. E8 la deja medible; los restos pasan a E9.

## Alcance

### 1. Panel de pozo (G09, G15)

Al seleccionar un pozo propio, el HUD muestra tres datos y se actualiza a 2 Hz mientras esté seleccionado:

- **Reserva** de la veta enlazada, en unidades de mena.
- **Tasa** real de extracción en mena/s, con el multiplicador de red/refinería ya aplicado (hoy `compute_extraction_multiplier` da 0,5 / 1,0 / ×bonus). Si el pozo no extrae por falta de energía, la tasa es 0 y el panel dice por qué.
- **Agotamiento** estimado: `reserva / tasa`, en `mm:ss`; con tasa 0 muestra “—”, nunca “∞” ni una división por cero.

Hoy `selection.gd` solo selecciona unidades; el pozo es una estructura. E8 agrega la selección de estructuras propias por clic (sin caja de selección, sin órdenes). No cambia cómo se seleccionan unidades.

### 2. Banco de medición (G16, G13)

Una escena `scenes/bench.tscn` que instancia el mundo real, spawnea N unidades propias y N enemigas, ordena un movimiento a todas y registra:

- **fps** promedio y p1 (peor 1%) durante 20 s con N = 50, 100 y 200 unidades totales.
- **Latencia de orden:** frames y ms desde el clic derecho hasta el primer frame con la unidad en estado de movimiento y el primer disparo del hook de audio de orden. Es latencia del lado del juego; **no** incluye latencia del driver de audio ni del monitor, y el informe lo dice.
- Escribe un `docs/medidas/e8-bench.md` con la tabla cruda, la versión de Godot, el renderer (`--rendering-method`) y el hardware donde corrió.

Requiere ventana (como `capture.tscn`): en `--headless` no hay framebuffer y el bench se niega a medir fps con código 2, igual que las capturas.

### 3. Trazabilidad

Se completan en `docs/GDD-ITEMS.md` las columnas Estado, Evidencia y Turno de **todas** las filas, con tres estados únicos: `verificado` (corrí algo y está citado), `parcial` (existe código, falta prueba o cifra) y `sin probar`. Las filas G05, G08, G11, G12, G14 y G17 quedan `sin probar` salvo que E8 las ejercite. No se toca `docs/GDD.md`.

## Reglas

- La tasa del panel sale de la misma función que usa la economía (`compute_extraction_multiplier` × `extraction_rate`); no se duplica la fórmula en el HUD.
- El panel no existe si el pozo no está seleccionado; no se muestra en el menú ni en la pausa.
- Una cifra medida se cita con su fuente (archivo y comando); una cifra no medida no entra a la tabla como `verificado`.
- El hardware objetivo se **declara** en el informe del bench; no se asume.

## Pruebas

- Seleccionar un pozo muestra reserva, tasa y agotamiento; deseleccionar oculta el panel.
- Con reserva 600 y tasa neta 2,0/s el agotamiento es `05:00`; con refinería en radio la tasa sube según `extraction_bonus` y el tiempo baja.
- Sin energía la tasa es 0, el tiempo es “—” y el panel indica falta de energía.
- Un pozo fuera de red muestra la tasa al 50%.
- Al agotarse la veta el panel muestra reserva 0 y “agotada” (la alerta `VETA AGOTADA` ya existe).
- El bench corre con N = 50/100/200 y produce el informe; con `--headless` sale con código 2 y un error explícito.
- Los 211 tests previos siguen pasando (corrida completa **sin** `--quit-after`, ver abajo).
- El runner sale con código distinto de 0 si se corta antes de `=== SUMMARY` (p. ej. con `--quit-after 5`); hay una prueba de ese guard.

## Criterios de aceptación medibles

| Criterio | Cómo se mide | Umbral |
|---|---|---|
| Panel de pozo correcto | tests nuevos en `run_tests.gd` | todos en verde |
| Regresión | `godot --headless --path . --scene res://tests/run_tests.tscn` | 211 + nuevos, 0 fallos, línea `=== SUMMARY` presente |
| fps con 200 unidades | `bench.tscn`, 20 s, hardware declarado | **se reporta**; el GDD pide 60: si no llega, queda `no cumple` y se abre deuda, no se oculta |
| Latencia de orden | `bench.tscn`, 100 órdenes | **se reporta** p50 y p95 en ms; el GDD pide ≤150 |
| Trazabilidad | `docs/GDD-ITEMS.md` | 17/17 filas con Estado y Turno; cada `verificado` cita evidencia |

E8 no promete que 60 fps ni 150 ms se cumplan: promete que van a estar medidos.

## Fuera de alcance

Chatarra y restos (G05, G11, G14), fosa al agotar una veta (G12), línea cortable (G08), Saturación, segunda y tercera facción, misión tutorial (G17), remapeo de teclas, optimización de rendimiento (si el bench muestra un problema, se documenta y va a E9).

## Decisiones de Gonzo

1. **Hardware objetivo: la Mac mini**, pero el dato lo registra el propio bench y no se escribe a mano: modelo de chip, RAM, renderer y versión de Godot, leídos en runtime (`OS`, `RenderingServer`, `Engine`, `sysctl` si hace falta). Cada cifra queda ligada a esa máquina.
2. **E8 como está.** Los restos (G11, G14) dependen de cifras que hoy no tienen línea base; medir antes de construir. Chatarra y restos quedan para E9.
3. **Se corrige el comando de tests** en el README y en el comentario de `tests/run_tests.gd` (sin `--quit-after`), **y el runner falla** si el proceso termina sin haber llegado a `=== SUMMARY` (regla `compuertas-medibles`: un check que corta antes de terminar no es verde). Entra al alcance de E8 como parte de Trazabilidad.

## Nota previa: el comando de tests del encargo da falso verde

`godot --headless --path . --scene res://tests/run_tests.tscn --quit-after 5` sale con código 0 pero corta a los 5 frames: imprime 134 `PASS`, cero `FAIL` y **nunca llega a `=== SUMMARY`** (los tests asíncronos de navegación, shell y ajustes no corren). El comando sin `--quit-after` corre los 211 casos. El runner ya llama a `quit()` al terminar, así que el flag sobra y enmascara fallos. Además, bajo un sandbox sin escritura en `user://`, dos casos de ajustes (`the music level is persisted` y `a reload restores the persisted music level`) fallan porque `settings.cfg` no se puede escribir; con escritura pasan.
