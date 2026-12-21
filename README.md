# VETA — corte E6 jugable

_[English overview](README.en.md)_

Slice 3D de un RTS de máquinas pesadas: dos facciones (Helix y Óxido), economía de
mena y energía, cuatro tipos de unidad, oleadas enemigas, victoria por demolición
de la Forja, niebla de guerra por celdas y minimapa táctico. Todo se construye con
mallas primitivas y materiales planos en código: no hay assets externos.

- **Motor:** Godot 4.7.2 (GDScript, sin plugins).
- **Estado:** P0 del corte E3 completo; E4 (niebla + minimapa), E5 (navegación) y E6 (audio sintetizado) implementados. Deuda conocida al final.
- **Documentos:** `docs/E3-SLICE.md` (alcance), `docs/E4-FOG-MINIMAP.md` (niebla y minimapa), `docs/E5-NAVIGATION.md` (navegación), `docs/E6-AUDIO.md` (audio), `docs/BRIEF-GRAFICO.md` (dirección de arte).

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
| Enfocar cámara | clic izquierdo en el minimapa |
| Silenciar audio | `M` (mute del bus Master) |
| Volumen general | `+` / `-` en pasos de 10% |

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
- **Niebla de guerra** (`scripts/fog_of_war.gd`): grilla de 64×64 celdas sobre el
  mapa de 120 m (celda de 1,875 m) con tres estados —inexplorada, explorada y
  visible—. Radios de visión: explorador 18 m, tanque/artillería/constructor
  12 m, estructuras 15 m, Forja 22 m. Se recalcula a 5 Hz, no cada frame. El
  overlay es un plano texturizado sobre el terreno y bajo el HUD; las unidades y
  estructuras enemigas se ocultan (y dejan de ser cliqueables) fuera de la
  visión. La exploración es acumulativa: lo ya visto queda en penumbra.
- **Minimapa** (`scripts/minimap.gd`): panel de 220×220 abajo a la derecha, sobre
  el catálogo de construcción. Render propio con `SubViewport` y cámara
  ortográfica cenital sobre el mismo mundo, más blips de facción para vetas,
  Forjas, estructuras y unidades. Borde ámbar de 1 px, fondo basalto, sin glass.
  Un clic mueve el foco de la cámara al punto correspondiente.
- **Audio sintetizado** (`scripts/audio_manager.gd`, autoload): buses `Master`,
  `Music` y `SFX`; todos los sonidos se generan en runtime como `AudioStreamWAV`
  PCM 16-bit a 44,1 kHz (envolventes, senos, cuadradas y ruido), sin archivos ni
  samples. Nueve efectos (clic de HUD, construcción, loop de pozo, disparo de
  tanque, artillería, explosión, alarma de oleada, victoria y derrota) y un loop
  industrial de 16 s a 75 BPM con drone grave, pulso metálico y ruido filtrado.
  El loop de pozo sigue el estado real de extracción; la música baja 6 dB en
  alertas y pantallas de fin. `M` mutea y `+`/`-` ajustan el Master en 10%. En
  headless el driver de audio es dummy: la suite verifica el API y los streams,
  no la reproducción audible.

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

Suite headless con 157 casos: economía, extracción y agotamiento, costos,
validación de colocación, daño/muerte, victoria/derrota, oleadas, movimiento,
cámara (clamp de zoom y foco), grupos de control, colisión pickable, tasas del
HUD, niebla (celdas visibles, exploradas y lejanas, enemigos ocultos), minimapa
(textura, blips, posición y clic) y audio (autoload, buses, diez streams PCM,
flags de loop, reproducción headless, mute con `M`, pasos de volumen y hooks de
construcción, disparo, muerte, oleada y pantalla final). Sale con código 0 solo
si todos pasan.

## Captura

```bash
timeout 60 godot --path . --scene res://scenes/capture.tscn
timeout 60 godot --path . --scene res://scenes/capture.tscn --rendering-driver opengl3
```

La escena espera unos frames, guarda `docs/capturas/e4-01.png` a 1600×900 y sale.
**Requiere renderer:** en `--headless` no hay framebuffer y la escena se niega a
escribir un PNG negro (sale con código 2 y un error explícito).

La captura mantiene la cámara de juego (pitch 52°, yaw 45°, FOV 35°) y baja a
~66 m de altura, enfocada entre la Forja y la fosa: entran la base con su
repetidora, el escuadrón seleccionado, la veta con su pozo, el cráter, la niebla
sobre el este sin explorar y el minimapa abajo a la derecha. La cámara jugable
arranca a 68 m y el jugador decide dónde mirar.

## Límites conocidos

- Audio del corte E6: sin sonido posicional 3D, voces, música dinámica por capas
  ni ajustes de audio en menú. La mezcla no está masterizada.
- Sin reparación con constructor (P1); sin balance fino ni niebla por altura.
- La niebla es por celda y de un solo equipo: no hay visión compartida entre
  aliados ni memoria de posiciones enemigas vistas.
- La IA enemiga es un director de oleadas con economía espejo simplificada, no
  un oponente completo.
- Un solo mapa de 120×120 m; el terreno decorativo (caminos, rocas, pretiles)
  es cosmético y no bloquea.
- La captura necesita entorno con ventana; en CI sin display solo corre headless
  la suite de tests.
