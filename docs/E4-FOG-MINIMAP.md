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

- `scripts/fog_of_war.gd` — grilla, visión y overlay. `visible` se recalcula
  entero en cada pasada y `explored` es monotónico; el estado de una celda se
  deriva de los dos arreglos, así que no hay un tercer buffer que pueda quedar
  desincronizado. Los nodos se coleccionan solo dentro del `World` de esa
  instancia de niebla, para que dos escenas vivas en el mismo árbol (tests) no
  se revelen entre sí.
- **Alfa y espacio de color.** El compositor 3D de Godot mezcla en espacio
  lineal: un alfa de 0,78 sobre negro solo quita ~51% de la luminancia sRGB, y
  0,38 casi no se nota. El overlay guarda los valores del contrato (0,78 / 0,38)
  como constantes y los convierte con `_linear_alpha` (`1 - (1-a)^2,2`) para que
  en pantalla queden 22% y 62% de luminancia, que es lo que pide el corte. El
  plano es `no_depth_test`: la niebla tapa el pozo de una celda sin explorar en
  vez de quedar cortada por él.
- El overlay cubre los 120 m de juego y un marco de cuatro planos sobre el
  delantal visual de 300 m; sin eso, el borde del mapa se leía como un anillo
  claro y conocido alrededor de un campo oscuro.
- `scripts/minimap.gd` — `SubViewport` de 220×220 con cámara ortográfica cenital
  (`size = 120`) sobre el mismo `world_3d`, más una capa de blips 2D: a 0,55
  px/m un tanque mide dos píxeles, así que las siluetas solas no alcanzan. Las
  vetas y los enemigos solo aparecen si la celda está explorada o visible. El
  marco ámbar se dibuja en la capa superior para que el render 3D no lo tape.
- **Verificación:** 17 casos nuevos en la suite headless (88 en total) y
  `docs/capturas/e4-01.png` a 1600×900 generada por `scenes/capture.tscn` con
  estado real del motor. En headless la captura sigue negándose a escribir.
