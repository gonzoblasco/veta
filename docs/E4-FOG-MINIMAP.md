# E4 — Niebla de guerra y minimapa

Objetivo: que el mapa deje de estar completamente revelado y que el jugador tenga un minimapa útil. Sin romper el corte E3.

## Niebla

- Grilla de 64×64 celdas sobre el mapa de 120×120 m (celda de 1,875 m).
- Tres estados por celda: **inexplorada** (negra, alfa 0,78), **explorada pero no visible** (oscura, alfa 0,38) y **visible** (sin overlay).
- Radios de visión: explorador 18 m, tanque/artillería/constructor 12 m, estructuras 15 m, Forja 22 m.
- Las unidades y estructuras enemigas solo se ven si su celda es visible; si no, se ocultan.
- Actualización a 5 Hz, no cada frame.
- El overlay se dibuja sobre el terreno y bajo el HUD; no tapa el minimapa.

## Minimapa

- Panel de 220×220 abajo a la derecha, por encima del catálogo de construcción.
- Render propio con `SubViewport` y cámara ortográfica cenital; muestra terreno, vetas, Forjas, unidades y estructuras con los colores de facción.
- Clic en el minimapa mueve el foco de la cámara al punto correspondiente.
- Borde ámbar fino, fondo basalto, sin glassmorphism.

## Tests

- Una celda cerca de una unidad propia queda visible.
- Una celda lejana queda inexplorada.
- Una unidad enemiga fuera de visión está oculta; al entrar en visión, aparece.
- El minimapa existe, tiene textura y no está vacío.
- El clic en el minimapa mueve el foco de la cámara.
- Los 71 tests previos siguen pasando.

## Fuera de alcance

Pathfinding, audio, balance, niebla por altura, visión compartida entre aliados.

## Implementación (2026-12-21)

- `scripts/fog_of_war.gd` — grilla, visión y máscara. `visible` se recalcula
  entero en cada pasada y `explored` es monotónico; el estado de una celda se
  deriva de los dos arreglos, así que no hay un tercer buffer que pueda quedar
  desincronizado. Los nodos se coleccionan solo dentro del `World` de esa
  instancia de niebla, para que dos escenas vivas en el mismo árbol (tests) no
  se revelen entre sí.
- `scripts/fog_of_war.gdshader` — **el frente de niebla es un shader, no una
  textura de 64×64 con filtro nearest.** La máscara guarda tres niveles (0
  visible, 0,62 explorado, 1,0 inexplorado); el shader la muestrea con filtro
  lineal y aplica `smoothstep` para abrir el frente a lo largo de una celda, así
  que la grilla de 1,875 m se lee como niebla y no como un diamante de escalones.
  El `smoothstep` vertical mezcla dos tonos: pizarra `#303845` para lo explorado
  y basalto frío `#101216` para lo inexplorado —el terreno tostado no decide el
  color—. Un ruido de valor muy suave modula el **color** y nunca el alfa: a
  0,99 de opacidad, un 1% de alfa es un cambio de 10× en cuánto terreno se ve, y
  eso se leía como estática.
- **Alfa y espacio de color.** El compositor 3D mezcla en espacio lineal, así
  que el 0,78 / 0,38 del contrato dejaba en pantalla 51% / 80% de la luminancia
  del terreno: eso era el "manto marrón" del primer pase. Los valores afinados
  (0,995 / 0,92) dan la separación real de tres estados. El plano usa
  `depth_test_disabled`: la niebla tapa el pozo de una celda sin explorar en vez
  de quedar cortada por él.
- Un solo plano de 300 m cubre el mapa y el delantal visual: el UV se calcula en
  espacio de mundo y se clampea, así que fuera del mapa gana la celda del borde
  y no queda un anillo claro sin niebla.
- `scripts/minimap.gd` — `SubViewport` de 220×220 con cámara ortográfica cenital
  (`size = 120`) sobre el mismo `world_3d`, más una capa de blips 2D: a 0,55
  px/m un tanque mide dos píxeles, así que las siluetas solas no alcanzan. Las
  vetas y los enemigos solo aparecen si la celda está explorada o visible. El
  marco ámbar se dibuja en la capa superior para que el render 3D no lo tape.
- **Composición de la captura:** un explorador recorre de verdad la base → el
  borde de la fosa, con una pasada de niebla cada 0,1 s; el corredor revelado y
  la banda explorada detrás son lo que esa unidad vio. La cámara queda a 66 m
  con el pitch y el yaw de juego, y el lado enemigo sigue bajo niebla.
- **Verificación:** 17 casos nuevos en la suite headless (88 en total) y
  `docs/capturas/e4-01.png` a 1600×900 generada por `scenes/capture.tscn` con
  estado real del motor. En headless la captura sigue negándose a escribir.
