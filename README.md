# VETA — corte E3 jugable

_[English overview](README.en.md)_

Slice 3D de un RTS de máquinas pesadas: dos facciones (Helix y Óxido), economía de
mena y energía, cuatro tipos de unidad, oleadas enemigas y victoria por demolición
de la Forja. Todo se construye con mallas primitivas y materiales planos en código:
no hay assets externos.

- **Motor:** Godot 4.7.2 (GDScript, sin plugins).
- **Estado:** P0 del corte E3 completo. Deuda conocida al final.
- **Documentos:** `docs/E3-SLICE.md` (alcance), `docs/BRIEF-GRAFICO.md` (dirección de arte).

## Cómo correr

```bash
cd projects/veta
godot --path .
```

La escena principal es `scenes/main.tscn`. Arranca con la Forja propia en
`(-42, 0, 0)`, la enemiga en `(42, 0, 0)` y tres vetas por lado.

## Controles

| Acción | Entrada |
|---|---|
| Paneo | `WASD` / flechas, o mouse en el borde de la pantalla |
| Zoom | rueda del mouse (25–90 m de altura) |
| Girar cámara | `Q` / `E` en pasos de 90° |
| Seleccionar | clic izquierdo sobre una unidad |
| Selección múltiple | arrastrar con clic izquierdo (caja visible) |
| Mover | clic derecho sobre el terreno |
| Ataque-move | `Shift` + clic derecho |
| Fuego concentrado | clic derecho sobre una unidad enemiga |
| Grupos de control | `Ctrl+1…9` asigna, `1…9` recupera |
| Construir | botones del catálogo inferior (Pozo, Repetidora, Refinería, Solar) |
| Cancelar construcción | clic derecho o `Esc` |

La cámara mantiene inclinación fija de 52° y yaw inicial de 45°: no sigue unidades
ni cambia a cámara de héroe. El foco se limita al mapa y el zoom nunca sale de
25–90 m.

## Qué incluye el corte

- **Cámara RTS** (`scripts/camera_controller.gd`): pitch 52°, yaw 45°, paneo por
  teclado y borde, zoom con rueda, límites de mapa, giro en pasos de 90°.
- **Selección y órdenes** (`scripts/selection.gd`): clic, caja de selección con
  rectángulo ámbar, mover, ataque-move, fuego concentrado y grupos `Ctrl+1–9`.
  Las unidades tienen cuerpo pickable (`StaticBody3D` en capa 1).
- **Economía** (`scripts/economy.gd`, `scripts/structure.gd`): vetas con reserva
  finita, pozo que extrae y consume energía, red por Forja/Repetidora (fuera de
  red rinde 50%), refinería con +50% en su radio, solar y Forja como fuentes.
  La base enemiga corre con su propio pool: no paga ni alimenta la economía del
  jugador.
- **Construcción** (`scripts/build_manager.gd` + HUD): el catálogo entra en modo
  colocación con un fantasma que se pega a la veta y cambia de color. Valida
  costo, límites del mapa, veta requerida, veta ya ocupada y separación entre
  estructuras. Un clic izquierdo construye, clic derecho o `Esc` cancela.
- **Unidades:** explorador, tanque, artillería (más alcance y cadencia lenta) y
  constructor. Ataque automático al detectar un enemigo cercano.
- **Combate e IA:** daño, muerte, restos que se liberan y oleadas enemigas cada
  90 s contra la Forja del jugador.
- **Victoria/derrota:** destruir la Forja enemiga gana; perder la propia pierde.
  La pantalla final muestra la causa.
- **HUD dinámico:** mena y energía con tasa neta real (un pozo solo consume
  energía mientras extrae), selección con cantidad y HP, cuenta regresiva de
  oleada y línea de alertas. Todo vive en los bordes; el centro queda libre.

### Estructuras

| Pieza | Mena | Energía/s | Radio de red | Nota |
|---|---:|---:|---:|---|
| Pozo | 50 | −5 | — | Debe ir sobre una veta con reserva |
| Repetidora | 0 | 0 | 30 m | Extiende la red |
| Refinería | 80 | −2 | 20 m | +50% a los pozos en su radio |
| Solar | 20 | +15 | 25 m | Fuente de energía |
| Forja | — | +10 | 40 m | Base; también da red |

## Tests

```bash
timeout 60 godot --headless --path . --scene res://tests/run_tests.tscn
```

Suite headless con 71 casos: economía, extracción y agotamiento, costos,
validación de colocación, daño/muerte, victoria/derrota, oleadas, movimiento,
cámara (clamp de zoom y foco), grupos de control, colisión pickable y tasas del
HUD. Sale con código 0 solo si todos pasan.

## Captura

```bash
timeout 60 godot --path . --scene res://scenes/capture.tscn
timeout 60 godot --path . --scene res://scenes/capture.tscn --rendering-driver opengl3
```

La escena espera unos frames, guarda `docs/capturas/e3-01.png` a 1600×900 y sale.
**Requiere renderer:** en `--headless` no hay framebuffer y la escena se niega a
escribir un PNG negro (sale con código 2 y un error explícito).

La captura mantiene la cámara de juego (pitch 52°, yaw 45°, FOV 35°) y baja a
~66 m de altura, enfocada entre la Forja y la fosa: entran la base con su
repetidora, el escuadrón seleccionado, la veta con su pozo y el cráter. La
cámara jugable arranca a 68 m y el jugador decide dónde mirar.

## Límites conocidos

- Sin niebla de guerra, minimapa, sonido ni reparación con constructor (P1).
- Sin pathfinding: las unidades avanzan en línea recta y pueden atravesarse.
- La IA enemiga es un director de oleadas con economía espejo simplificada, no
  un oponente completo.
- Un solo mapa de 120×120 m; el terreno decorativo (caminos, rocas, pretiles)
  es cosmético y no bloquea.
- Sin balance fino de costos ni tiempos.
- La captura necesita entorno con ventana; en CI sin display solo corre headless
  la suite de tests.
