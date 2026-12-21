# E3 — Primer corte jugable

Objetivo: un slice 3D de VETA que se pueda jugar de punta a punta en Godot 4.7.2. No es el juego completo: es la prueba de que el bucle económico y el combate se sostienen.

## P0 — obligatorio

1. **Proyecto Godot** en `projects/veta/` con `project.godot`, escena principal y scripts. Sin assets externos: mallas primitivas, materiales planos y colores de la paleta.
2. **Cámara RTS:** pitch 52°, yaw 45°, paneo con WASD/borde, zoom con rueda, límites de mapa. No cámara de héroe.
3. **Selección y órdenes:** clic, caja de selección, clic derecho para mover, modificador para atacar-mover, grupos Ctrl+1–9.
4. **Economía:**
   - Vetas con reserva finita visible.
   - Pozo de extracción construible sobre la veta; extrae mena y consume energía.
   - La veta se agota y el pozo deja de producir; el terreno muestra una fosa.
   - Red: el pozo debe estar dentro del radio de la Forja o de una repetidora; si no, rinde 50%.
   - Refinería: +50% de rendimiento a los pozos en su radio.
   - Energía: Forja +10/s, solar +5/s; pozos y unidades consumen. HUD con tasa neta.
5. **Unidades:** 4 tipos con roles distintos: explorador, tanque, artillería y constructor. El constructor levanta pozos, repetidoras, refinerías y solares.
6. **Combate:** daño, muerte, restos que desaparecen; ataque automático al estar cerca. La artillería tiene alcance mayor y cadencia lenta.
7. **IA enemiga:** base espejo, economía simplificada y oleadas cada 90 s contra la Forja del jugador.
8. **Victoria/derrota:** destruir la Forja enemiga gana; perder la propia pierde. Pantalla final con causa concreta.
9. **HUD:** barra superior con mena/energía y tasas netas; panel de selección; menú de construcción; alertas. Todo en los bordes, centro despejado.
10. **Tests headless:** `godot --headless --path . --script res://tests/run_tests.gd` con al menos: extracción y agotamiento, costo de construcción, daño/muerte, condición de victoria. Salida con `PASS` por caso y código 0.
11. **Captura:** `docs/capturas/e3-01.png` generada por el propio proyecto (script de captura), con terreno, dos facciones y HUD.
12. **README:** cómo correr, controles, alcance del slice y deuda conocida.

## P1 — si el tiempo alcanza

- Minimapa con vetas y unidades.
- Niebla de guerra simple.
- Sonidos sintetizados para extracción, disparo y derrumbe.
- Reparación con constructor.
- Segundo tipo de veta o chatarra de restos.

## Fuera de alcance

Campaña, Coro Térmico jugable, editor de mapas, multijugador, 200 unidades, export web, arte externo, música.

## Reglas

- Godot 4.7.2, GDScript. Nada de plugins externos.
- `.godot/` no se versiona; `*.import` y `*.uid` sí.
- Commits atómicos con rutas explícitas; nunca `git add -A` ni `git add .`. No push.
- El reporte no es prueba: pegar la salida cruda de los tests y de la captura.
- Si algo no se pudo, decirlo con el error exacto; no marcar verde lo que no corrió.
