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
