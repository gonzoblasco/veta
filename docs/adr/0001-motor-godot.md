# ADR-0001 — Motor del prototipo: Godot 4.x

- **Estado:** Aceptado
- **Fecha:** 2026-12-20
- **Decide:** Gonzalo
- **Contexto:** VETA, RTS 3D open source para portfolio público. Primer corte E3 con 200 unidades objetivo y verificación local.

## Decisión

El prototipo se construye en **Godot 4.7.2** (versión instalada y medida con `godot --version`). La exportación web se evalúa después del primer corte; no es un requisito de E3.

## Por qué

- Motor 3D nativo con física, navegación y render listos; el esfuerzo se va al RTS, no al motor.
- Corre y se verifica localmente en la Mac mini; FABRICA ya tiene un adaptador Godot con invariantes medidos.
- Open source y exportable a escritorio y web, sin licencias por asiento.
- Escenas y recursos en texto: el repo es revisable y el agente puede iterar sin editor visual.

## Alternativas descartadas

| Alternativa | Por qué no ahora |
|---|---|
| three.js | Web-first y demo trivial de compartir, pero un RTS 3D con pathfinding, selección y 200 unidades exige construir más subsistema a mano. Queda como opción para una demo web posterior. |
| Unity | Licencia y ecosistema más pesados; no aporta nada que el prototipo necesite. |
| Bevy | Motor prometedor, pero el tooling y la iteración visual todavía cuestan más que el problema del juego. |

## Consecuencias

- La versión `4.7.2` es parte del build y se registra en el README.
- `.godot/` no se versiona; `*.import` y `*.uid` sí.
- La verificación corre por `godot --headless` y capturas; un build que “corre” no prueba que se vea bien.
- Si la exportación web no rinde con 200 unidades, el portfolio publica build de escritorio y video; la demo web se recorta a un slice.

## Pendiente

- Aprobación de Gonzalo.
- Medir el primer corte con 200 unidades antes de prometer web.
