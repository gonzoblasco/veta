# E5 — Navegación y separación

Objetivo: que las unidades dejen de atravesarse y de cruzar el pozo central. Sin tocar economía, combate ni HUD.

## Navegación

- `NavigationRegion3D` horneada sobre el mapa de 120×120 m, con el pozo central como hueco y los bordes como límite.
- Las unidades usan `NavigationAgent3D`; la orden de mover fija `target_position` y el agente devuelve el siguiente punto del camino.
- Si el destino cae dentro del pozo o fuera del mapa, se corrige al punto navegable más cercano.
- La navegación corre en `_physics_process`; no se recalcula el camino cada frame si el destino no cambió.

## Separación

- Separación local entre unidades aliadas y enemigas: si dos unidades quedan a menos de 1,2 m, se empujan suavemente sin teletransporte.
- Un grupo que recibe una orden de mover reparte destinos en un radio de 1,5 m por unidad para no apilarse en un punto.
- La separación no debe impedir atacar ni entrar en rango.

## Pruebas

- Una unidad ordenada al otro lado del pozo llega sin entrar en el hueco.
- Dos unidades con el mismo destino terminan a más de 1 m.
- Un grupo de 6 unidades recibe 6 destinos distintos.
- El camino se recalcula al cambiar de destino.
- Los 88 tests previos siguen pasando.

## Fuera de alcance

Flow fields para 200 unidades, formación militar, evitar unidades enemigas en movimiento, audio, balance.
