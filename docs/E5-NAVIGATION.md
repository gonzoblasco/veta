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

## Implementación (2026-12-21)

- **`scripts/navigation.gd` — horneado en runtime, sin editor.** El
  `NavigationRegion3D` no depende de un bake guardado ni de un `.res`: arma un
  `NavigationMeshSourceGeometryData3D` con las caras de un anillo generadas en
  GDScript y llama a `NavigationServer3D.bake_from_source_geometry_data()` en
  `_ready`. Es el método que documenta el motor para geometría procedural; el
  bake desde `MeshInstance3D` en headless devuelve cero polígonos porque la
  geometría visual vive en la GPU. Costo medido: 1–2 ms, 24 polígonos con
  `cell_size = 0.5`.
- **Geometría del anillo.** Radio interior 13,5 m (pozo de 10,5 m + 3 m de
  despeje, para que el cuerpo de la unidad no roce el borde) y borde exterior
  cuadrado a ±58 m: un anillo circular habría recortado las cuatro esquinas del
  mapa jugable. Las caras se emiten con normales hacia +Y; con el giro opuesto
  Recast las descarta y hornea un navmesh vacío.
- **Agente por unidad.** `unit.gd` crea un `NavigationAgent3D` (radio 0,5,
  altura 1,75, avoidancia del servidor apagada: la separación es propia). La
  orden fija `target_position`; el avance lee `get_next_path_position()` en
  `_physics_process`. Solo se vuelve a pedir camino cuando el destino cambió
  (órdenes explícitas siempre, persecución con umbral de 0,75 m),
  `path_updates` lo expone. Si el servidor todavía no sincronizó o el agente
  devuelve su propia posición, la unidad espera un tick en vez de cortar recto
  por el pozo.
- **Destinos inválidos.** `clamp_point()` recorta primero geométricamente
  (cuadrado del mapa, radio del hueco) y después ajusta con
  `map_get_closest_point()` cuando el mapa ya sincronizó. Así una orden dentro
  del pozo termina sobre el anillo, no en el fondo.
- **Separación local.** Pares a menos de 1,2 m se empujan con una fracción
  topeada del paso propio de la unidad (40 % de `speed * delta`), así el
  acercamiento nunca se cancela y no hay teletransporte; dos unidades
  coincidentes eligen direcciones opuestas según su id. Una unidad que ya está
  disparando desde rango conserva su lugar: la separación no la saca del rango
  de ataque.
- **Reparto de grupo.** `SelectionManager.spread_destinations()` usa ángulo
  dorado y radio `1,5 * sqrt((i + 0,5) / n)`: seis destinos distintos dentro de
  un radio de 1,5 m, sin apilarse en el borde.
- **Verificación.** 23 casos nuevos (111 en total): el cruce del pozo nunca
  baja de 13,43 m del centro, dos unidades al mismo punto terminan a 1,20 m,
  seis unidades reciben seis destinos y el camino no se repite sin destino
  nuevo. `timeout 20 godot --headless --path . --quit-after 3` arranca sin
  errores. Economía, combate, niebla, minimapa y HUD quedaron intactos.
