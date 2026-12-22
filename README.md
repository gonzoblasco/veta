# VETA — corte E7 jugable

_[English overview](README.en.md)_

Slice 3D de un RTS de máquinas pesadas: dos facciones (Helix y Óxido), economía de
mena y energía, cuatro tipos de unidad, oleadas enemigas, victoria por demolición
de la Forja, niebla de guerra por celdas, minimapa táctico, audio sintetizado y un
shell de juego con intro, menú, pausa y ajustes. Todo se construye con mallas
primitivas y materiales planos en código: no hay assets externos.

- **Motor:** Godot 4.7.2 (GDScript, sin plugins).
- **Estado:** P0 del corte E3 completo; E4 (niebla + minimapa), E5 (navegación),
  E6 (audio sintetizado) y E7 (menú, pausa y ajustes) implementados. E8 (panel
  de pozo y banco de medición) implementado; la medición está en
  `docs/medidas/e8-bench.md`. E9 (colisión entre unidades, ficha de selección y obra
  visible) implementado: `docs/E9-LEGIBILIDAD-Y-COLISION.md`, capturas en
  `docs/capturas/e9-*.png`, bench en `docs/medidas/e9-bench-*`. Deuda conocida al final.
- **Documentos:** `docs/E3-SLICE.md` (alcance), `docs/E4-FOG-MINIMAP.md` (niebla y
  minimapa), `docs/E5-NAVIGATION.md` (navegación), `docs/E6-AUDIO.md` (audio),
  `docs/E8-READABLE-DRILL-BASELINE.md` (panel de pozo y línea base medida),
  `docs/E7-MENUS.md` (menú, pausa y ajustes), `docs/BRIEF-GRAFICO.md` (dirección
  de arte).

## Cómo correr

```bash
cd projects/veta
godot --path .
```

La escena de arranque es `scenes/app.tscn`: intro con el logo VETA, menú principal
y, recién al pulsar **Empezar**, la partida. El mundo (`scenes/main.tscn`) no se
instancia en el menú: se genera al empezar, con la Forja propia en `(-42, 0, 0)`,
la enemiga en `(42, 0, 0)` y tres vetas por lado.

## Flujo (E7)

1. **Intro:** logo VETA y “click para empezar”. El click habilita el audio;
   también se saltea con `Esc`, `Enter` o `Espacio`.
2. **Menú principal:** Empezar, Cómo jugar, Ajustes y Salir. `Salir` cierra la
   aplicación solo en un build de escritorio; en el editor queda deshabilitado.
3. **Cómo jugar:** objetivo y lista completa de controles, con volver.
4. **Ajustes:** Master, Música y SFX de 0 a 100, mute y volver. Se aplican al
   instante y se guardan en `user://settings.cfg`.
5. **Partida:** el mundo se genera al pulsar Empezar. El HUD solo existe acá.
6. **Pausa:** `Esc` congela el árbol y muestra Reanudar, Ajustes, Reiniciar y
   Menú principal. La música se duckea 6 dB, el loop de pozo y los SFX se cortan.
   `Esc` reanuda; dentro de Ajustes, `Esc` vuelve a la lista de pausa.
7. **Fin:** victoria o derrota con la causa concreta y botones Reintentar y Menú
   principal. El HUD de partida queda oculto.

En menús no se simula el mundo ni se dibuja el HUD de partida: el menú principal
no tiene mundo instanciado y la pausa detiene el árbol completo.

## Controles

| Acción | Entrada |
|---|---|
| Paneo | `WASD` / flechas, o mouse en el borde de la pantalla |
| Zoom | rueda del mouse (25–90 m de altura) |
| Girar cámara | `Q` / `E` en pasos de 90° |
| Seleccionar | clic izquierdo sobre una unidad, o sobre una estructura propia (muestra el panel del pozo) |
| Selección múltiple | arrastrar con clic izquierdo (caja visible) |
| Mover | clic derecho sobre el terreno |
| Ataque-move | `Shift` + clic derecho |
| Fuego concentrado | clic derecho sobre una unidad enemiga |
| Grupos de control | `Ctrl+1…9` asigna, `1…9` recupera |
| Construir | botones del catálogo inferior (Pozo, Repetidora, Refinería, Solar) |
| Cancelar construcción | clic derecho o `Esc` |
| Minimapa | clic izquierdo en el minimapa |
| Silenciar audio | `M` (mute del bus Master) |
| Volumen general | `+` / `-` en pasos de 10% |
| Pausa | `Esc` |
| Reanudar | `Esc` en pausa |

La cámara mantiene inclinación fija de 52° y yaw inicial de 45°: no sigue unidades
ni cambia a cámara de héroe. El foco se limita al mapa y el zoom nunca sale de
25–90 m.

## Qué incluye el corte

- **Shell de juego** (`scripts/app.gd`, `scripts/pause_menu.gd`,
  `scripts/settings_panel.gd`, `scripts/ui_kit.gd`): intro con logo y
  click-to-start (desbloquea el audio), menú principal, cómo jugar, ajustes y la
  partida como pantalla separada. El mundo se instancia recién en Empezar; la
  pausa congela el árbol y la pantalla final ofrece reintentar o volver al menú.
  Toda la UI se arma con overrides de tema: paneles basalto, líneas ámbar de
  1 px, sin texturas ni fuentes externas.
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
- **Panel de pozo** (`scripts/drill_panel.gd`, E8): al seleccionar un pozo propio
  muestra reserva de la veta, tasa real de extracción en mena/s y el tiempo
  hasta agotarla (`mm:ss`). La tasa sale de `Structure.net_extraction_rate`, la
  misma función que usa el tick de economía. Sin energía la tasa es 0, el tiempo
  es `—` y el panel dice por qué; con la veta vacía dice `agotada`. Se refresca a
  5 Hz y se oculta sin pozo seleccionado, en la pausa y en los menús. Seleccionar
  una estructura es solo un clic: no hay caja ni órdenes para estructuras, y un
  clic derecho sobre un pozo manda la orden al suelo bajo el cursor.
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
timeout 180 godot --headless --path . --scene res://tests/run_tests.tscn
```

**No agregar `--quit-after`.** Ese flag corta la suite a unos pocos frames, antes
de los casos async (navegación, shell, ajustes), y la corrida incompleta no es
verde. El runner tiene un guard: si el proceso termina antes de llegar a
`=== SUMMARY`, sale con código 2. Verificado con `--quit-after 5`: sale con
código 2 y sin línea SUMMARY (134 PASS parciales).

Con el comando correcto y escritura en `user://` (fuera de un sandbox que la
bloquee), la corrida completa sale con código 0 y `=== SUMMARY: 373 passed,
0 failed ===`. Bajo sandbox sin escritura en `user://`, los dos casos de ajustes
fallan porque no pueden escribir `settings.cfg`.

Suite headless con 343 casos: 216 de E3–E7, 40 de E8 y 87 de E9 (19 de colisión y
separación, 68 de ficha de selección y obra visible: tiempos 8/5/10/6 s, sin extraer ni dar red
ni energía durante la obra, alertas `EN OBRA`/`CONSTRUCCIÓN COMPLETA`, pausa, ficha de
unidad, grupo y estructura, oculta en pausa). Los de E8 son la tasa
compartida del pozo (red, refinería, sin energía, veta vacía, tick de economía),
la red por equipo (una repetidora o refinería enemiga no cambia la tasa de un
pozo propio, y al revés),
el panel de pozo (reserva, tasa, `05:00` con 600 a 2,0/s, refinería, sin energía,
fuera de red, `agotada`, refresco a 5 Hz, pausa y deselección) y la selección de
estructuras propias por clic (las unidades siguen igual; un clic derecho sobre el
pozo da la orden al suelo). Los de E3–E7 cubren economía, extracción y
agotamiento, costos,
validación de colocación, daño/muerte, victoria/derrota, oleadas, movimiento,
cámara (clamp de zoom y foco), grupos de control, colisión pickable, tasas del
HUD, niebla (celdas visibles, exploradas y lejanas, enemigos ocultos), minimapa
(textura, blips, posición y clic), audio (autoload, buses, diez streams PCM,
flags de loop, reproducción headless, mute con `M`, pasos de volumen y hooks de
construcción, disparo, muerte, oleada y pantalla final) y shell E7 (menú sin
mundo, Empezar genera el mundo, pausa con árbol congelado y HUD oculto, ajustes
que cambian el bus y persisten, mute que recuerda el volumen, reinicio limpio y
pantalla final con reintentar/menú). Sale con código 0 solo si todos pasan.

## Captura

```bash
timeout 60 godot --path . --scene res://scenes/capture_menu.tscn
timeout 60 godot --path . --scene res://scenes/capture.tscn
timeout 60 godot --path . --scene res://scenes/capture.tscn --rendering-driver opengl3
```

`capture_menu.tscn` instancia el shell real, saltea la intro como lo haría el
primer click y guarda el menú principal en `docs/capturas/e7-menu.png` a
1600×900. `capture.tscn` espera a que la navegación sincronice, corre al
explorador hasta el borde de la fosa con frames reales y guarda
`docs/capturas/e4-01.png`. **Requieren renderer:** en `--headless` no hay
framebuffer y ambas escenas se niegan a escribir un PNG negro (salen con código
2 y un error explícito).

La captura de partida mantiene la cámara de juego (pitch 52°, yaw 45°, FOV 35°)
y baja a ~66 m de altura, enfocada entre la Forja y la fosa: entran la base con su
repetidora, el escuadrón seleccionado, la veta con su pozo, el cráter, la niebla
sobre el este sin explorar y el minimapa abajo a la derecha. La cámara jugable
arranca a 68 m y el jugador decide dónde mirar.

## Banco de medición (E8)

```bash
godot --path . --scene res://scenes/bench.tscn
```

`scenes/bench.tscn` corre el mundo real (`main.tscn`) con 50, 100 y 200 unidades
(mitad propias, mitad enemigas, sin combate ni oleadas). Mueve a todas y las
mantiene en movimiento 20 s: mide fps promedio y p1 (1% peor), y después la
latencia de 100 órdenes por N, desde la llamada a `order_move` hasta el primer
frame de física con la unidad desplazada. El hardware (chip, RAM, renderer,
versión de Godot, vsync y refresco de pantalla) lo lee el propio bench en runtime
y lo escribe en `docs/medidas/e8-bench.md`, junto con la tabla cruda.

Vsync: por defecto el bench respeta el vsync del proyecto; `-- --vsync=off` lo
desactiva y quita el tope de `max_fps`. Cada modo escribe su bloque en
`docs/medidas/e8-bench-raw.json` y el informe muestra una tabla por modo, con el
modo leído en runtime.

Necesita ventana y GPU: en `--headless` sale con código 2 y un error explícito,
igual que `capture.tscn`. Para una prueba rápida de que corre, sin escribir el
informe: `godot --path . --scene res://scenes/bench.tscn -- --duration=3`.

Solo el informe de 20 s es una medición. Ver `docs/medidas/e8-bench.md` para la
máquina, la tabla y las limitaciones.

## Límites conocidos

- Bench: la latencia de orden es del lado del juego; no incluye el driver de audio
  ni el monitor. El slice no tiene hook de audio para órdenes, así que esa
  latencia no se mide. El fps es cadencia del bucle principal, no frames
  presentados. En la medición de E8 el resultado con vsync y sin vsync fue igual
  (ver `docs/medidas/e8-bench.md`): el tope del refresco no se vio en esta máquina.
- Test de navegación «baked path around the pit»: resuelto en E8. La región del
  test se consultaba tras dos frames fijos, pero el servidor de navegación
  sincroniza en su propio calendario; en el orden con E8 antes de la navegación
  la sincronización caía un frame después. El test ahora espera a que la región
  esté sincronizada (`_add_navigation` en `tests/run_tests.gd`). Riesgo abierto:
  `app.gd` reinicia la partida liberando el mundo anterior y creando otro en el
  mismo `World3D`; no se midió si el camino se ve afectado en el juego.
- Audio: sin sonido posicional 3D, voces ni música dinámica por capas. La mezcla
  no está masterizada. Los ajustes solo cubren Master/Música/SFX.
- Shell E7: sin campaña, guardado de partida, opciones gráficas, remapeo de teclas
  ni localización. El menú y la pausa no tienen navegación por teclado (salvo
  `Esc`); `Salir` queda deshabilitado en el editor.
- Sin reparación con constructor (P1); sin balance fino ni niebla por altura.
- La niebla es por celda y de un solo equipo: no hay visión compartida entre
  aliados ni memoria de posiciones enemigas vistas.
- La IA enemiga es un director de oleadas con economía espejo simplificada, no
  un oponente completo.
- Un solo mapa de 120×120 m; el terreno decorativo (caminos, rocas, pretiles)
  es cosmético y no bloquea.
- La captura necesita entorno con ventana; en CI sin display solo corre headless
  la suite de tests.
