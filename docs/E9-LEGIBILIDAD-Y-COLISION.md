# E9 — Legibilidad de la partida y colisión entre unidades

Objetivo: corregir tres problemas que Gonzo detectó jugando el corte E8: las unidades se atraviesan, la unidad seleccionada no dice nada y no se sabe qué se está construyendo. Se hace antes de restos y chatarra (E10), porque ese slice agrega más cosas a la pantalla y hoy ya cuesta leer qué pasa. Sin tocar niebla, audio, IA enemiga ni el diseño de oleadas.

## Estado actual (leído en el código, no medido en juego)

- **Colisión:** las unidades son `Node3D` que se mueven por `global_position`. No hay cuerpos físicos que bloqueen: solo un empuje suave (`SEPARATION_RADIUS` 1,2 m, tope 40% del paso por frame, `scripts/unit.gd:34-37`). Evita el apilado exacto, no el cruce. El `NavigationAgent3D` tiene `radius = 0.5` y la avoidance del servidor está desactivada. El empuje recorre `get_nodes_in_group("unit")` por unidad y por frame: O(N²), con 200 unidades es la sospecha principal del p1 de 54 fps del bench de E8 (**sospecha, no medida**).
- **Selección:** una sola línea `SELECCION · N UNIDADES · HP a/b` abajo a la izquierda (`scripts/main.gd`). Para una estructura muestra solo el tipo. No hay tipo de unidad, daño, alcance ni estado.
- **Construcción:** `place_structure` descuenta el costo y crea la estructura en el mismo instante. No existe tiempo de obra ni progreso; no hay ninguna señal visual de «se está construyendo».

## Alcance

### 1. Colisión blanda con distancia mínima

Sin cuerpos físicos ni `CharacterBody3D`: se mantiene el modelo actual (navmesh + posición), pero la separación pasa a ser una restricción de distancia mínima.

- **Rejilla espacial** (hash por celda de 2 m) para vecinos: elimina el O(N²) y el `get_nodes_in_group` por frame.
- **Radio de contacto por unidad** (hoy 0,5 m, el del `NavigationAgent3D`; se confirma contra el tamaño visual de cada tipo en la captura). Dos unidades no deben quedar más cerca que `0,85 × (r₁ + r₂)` salvo transitorios de ≤ 0,5 s.
- La corrección es posicional y proporcional a la penetración (no un 40% fijo del paso), con tope por frame para que no haya teletransporte. Una unidad que dispara desde su alcance conserva el comportamiento actual (no se la saca de rango).
- Las unidades en reposo ceden ante las que se mueven (se las empuja); dos unidades que se cruzan se rodean, no se detienen mutuamente.

Alternativas descartadas por ahora: avoidance del `NavigationServer` (RVO; no garantiza distancia mínima y su costo es opaco) y cuerpos físicos (cambia el modelo de movimiento de todo el slice y el pathing sobre navmesh). Se reabre solo si la medición muestra que la rejilla no alcanza.

### 2. Ficha de selección

Reemplaza la línea de texto por una ficha en el borde inferior izquierdo, mismo estilo de UI (basalto, línea ámbar 1 px, sin texturas):

- **Una unidad:** tipo, barra de vida con `a/b`, daño, alcance y estado (`quieta`, `en movimiento`, `atacando`).
- **Varias unidades:** conteo por tipo y barra de vida agregada.
- **Estructura propia:** tipo y estado (`en obra 62%`, `operativa`, `fuera de red`, `sin energía`). El pozo conserva su panel de E8.
- La ficha se oculta en menú y en pausa, y con nada seleccionado.

### 3. Obra visible

- **Tiempo de obra por estructura.** Valores iniciales **propuestos** (el GDD no da cifras; se cambian con tu OK): Pozo 8 s, Repetidora 5 s, Refinería 10 s, Solar 6 s. La Forja inicial nace construida.
- Durante la obra la estructura **no extrae, no da red y no entrega energía**; el costo se paga al empezar (como hoy).
- Indicador en el mundo: barra de progreso sobre la estructura y fantasma/material translúcido hasta completarse; al terminar, el golpe de audio de construcción que ya existe pasa de «al colocar» a «al completar».
- Línea de alerta de HUD: `EN OBRA · POZO 62%` mientras haya una, y `CONSTRUCCIÓN COMPLETA` al terminar.
- La IA enemiga y los tests existentes construyen con `free_placement`/inmediato: la base enemiga inicial no cambia.

## Reglas

- Una cifra de rendimiento se mide con el bench de E8, **3 corridas** por condición (la dispersión del p1 ya mostró ser grande), se reporta mediana y rango. No se afirma una mejora con una sola corrida.
- Lo visual se verifica con captura (`docs/capturas/e9-*.png`) en ventana real; `--headless` no tiene framebuffer.
- No se cambian costos de mena/energía ni tasas de extracción; solo se agrega el tiempo de obra.
- No se toca `docs/GDD.md`. Si el tiempo de obra contradice el GDD, se avisa antes.

## Pruebas

- Con 100 unidades dando una orden a un mismo punto: distancia mínima por par ≥ `0,85 × (r₁ + r₂)` al asentarse (≤ 5 s), y nunca coincidentes. Se mide también con dos grupos que se cruzan.
- Una unidad que ataca desde su alcance no es sacada del alcance por la separación.
- El tiempo de frame de la separación con 200 unidades baja respecto de la línea base (se mide el costo del paso de separación solo, y el p1 del bench).
- Ficha: una unidad, varias unidades y estructura muestran los campos listados; oculta en menú/pausa y sin selección.
- Obra: antes de completarse la estructura no extrae ni da red (tasa 0 y sin red); después sí. El progreso avanza con el tiempo del juego y se detiene en pausa.
- Alerta de HUD `EN OBRA` y `CONSTRUCCIÓN COMPLETA` en los momentos correctos.
- Captura de la ficha y de una obra en curso.
- Los 256 tests previos siguen pasando (corrida completa sin `--quit-after`, con la línea `SUMMARY`).

## Criterios de aceptación medibles

| Criterio | Cómo se mide | Umbral |
|---|---|---|
| Sin cruces | test con 100 unidades a un punto | distancia mínima por par ≥ 0,85 × (r₁ + r₂) tras 5 s |
| Costo de separación | micro-medición del paso, 200 unidades | **se reporta** antes/después; no debe empeorar |
| Rendimiento global | `bench.tscn` sin vsync, 3 corridas | **se reporta** mediana y rango; el GDD pide p1 ≥ 60 y no se promete |
| Ficha | tests + captura | campos listados presentes |
| Obra | tests + captura | no opera hasta completarse |
| Regresión | suite completa | 256 + nuevos, 0 fallos, línea `SUMMARY` |

## Fuera de alcance

Cuerpos físicos y avoidance RVO, producción de unidades, cola de construcción, cancelación de obra, reparación, remapeo de teclas, restos y chatarra (E10), optimización general del rendimiento fuera del paso de separación.

## Decisiones que necesito de Gonzo

1. **Tiempos de obra** (8/5/10/6 s) y que durante la obra la estructura no opere: ¿ok o querés otros valores?
2. **Modelo de colisión:** ¿aprobás la rejilla + distancia mínima sobre el modelo actual, o preferís cuerpos físicos aunque cueste más?
3. **Radio de contacto:** lo confirmo contra el tamaño visual de cada tipo con captura antes de fijar el umbral; ¿ok?
