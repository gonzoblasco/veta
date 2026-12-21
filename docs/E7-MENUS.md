# E7 — Menú, pausa y ajustes

Objetivo: que el proyecto se comporte como un juego y no como una escena que arranca sola. Sin tocar economía, navegación ni combate.

## Flujo

1. **Intro / título:** pantalla con el logo VETA y “click para empezar” (necesario para desbloquear audio). Se puede saltear.
2. **Menú principal:** Empezar, Cómo jugar, Ajustes, Salir.
3. **Cómo jugar:** lista de controles y objetivo; volver.
4. **Ajustes:** volumen Master, Música y SFX con sliders; mute; se guardan en `user://settings.cfg` y se aplican al instante.
5. **Partida:** el mundo se genera al pulsar Empezar, no al cargar la escena.
6. **Pausa:** `Esc` detiene el árbol, muestra Reanudar, Ajustes, Reiniciar y Menú principal. La música baja o se pausa; el resto del audio se corta.
7. **Fin:** victoria/derrota con causa, botones Reintentar y Menú principal.

## Reglas

- En menús no se ve el HUD de partida ni se simula el mundo.
- `Esc` en pausa vuelve al juego; en ajustes vuelve a la pantalla anterior.
- Los sliders no permiten valores fuera de 0–100; el mute recuerda el volumen previo.
- El botón Salir cierra la aplicación solo en builds de escritorio; en editor no.
- La captura de menú se guarda en `docs/capturas/e7-menu.png` a 1600×900.

## Pruebas

- El menú principal aparece al iniciar y el mundo no está simulado.
- Empezar genera el mundo y oculta el menú.
- `Esc` pausa y reanuda; el árbol queda detenido.
- Ajustes cambia el volumen del bus y persiste al volver.
- Reiniciar vuelve a una partida limpia.
- Fin muestra causa y permite reintentar o volver al menú.
- Los 157 tests previos siguen pasando.

## Fuera de alcance

Campaña, guardado de partida, opciones gráficas, remapeo de teclas, localización.
