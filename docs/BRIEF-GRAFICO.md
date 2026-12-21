# VETA — Brief gráfico (E2)

> Destino: propio (PC, open source). Motor pendiente de ADR. Este brief manda sobre el primer prompt y no depende del motor: los valores son metros, segundos y hex.

**Idea en una frase:** un RTS de máquinas pesadas donde cada veta que excavás reescribe el mapa y la línea de frente.

**Referencias visuales:** Total Annihilation (siluetas de unidad y escala), Supreme Commander (zoom real), Factorio (honestidad industrial, cintas y pozos), fotografía de minería a cielo abierto (terrazas, polvo, caminos de acarreo). Nada de fantasía ni neón.

## Cámara

- Perspectiva 3/4 con inclinación de **50–55°**, yaw inicial 45°, giro por pasos de 90°.
- Zoom de **25 a 90 m** de altura, FOV 35°. El horizonte queda visible.
- Siempre visible: contorno de la veta, líneas de red y silueta de unidad a zoom máximo.

## Estilo de arte

Low-poly **flat-shaded** con tres tonos por material (base, medio, desgaste) y desgaste por vertex color. Bordes biselados, hydráulica expuesta, sin cromo, sin PBR fotorrealista, sin contornos salvo selección. Bloom ≤ 0,3. Terreno con terrazas de explotación, escombreras y caminos de acarreo.

## Paleta

| Hex | Rol |
|---|---|
| `#26241F` | Basalto: fondo, sombras, paneles |
| `#C9B79A` | Caliza: terreno, polvo, caminos |
| `#D9A21B` | Amarillo Helix: selección propia, acentos de UI |
| `#B04A2A` | Óxido: Enjambre, estructuras dañadas |
| `#E9E3D6` | Cerámica: Coro, texto principal |
| `#D9432F` | Peligro: solo alertas, enemigos y fuego hostil |

El calor del Coro usa `#F2A33A`, derivado del amarillo; no es color de peligro.

## Lenguaje por facción

- **Helix:** rectilínea y simétrica, orugas, plumas y cangrejos de izaje, franjas de peligro. Se lee como un edificio que aprendió a moverse.
- **Óxido:** asimétrica, juntas expuestas, patas de insecto, placas desparejas. Se lee como chatarra que aprendió a caminar.
- **Coro:** cáscaras cerámicas lisas, segmentos, bobinas y costuras incandescentes; sin orugas. Se lee como un horno que respira.

Prueba de silueta: a 64 px de alto y relleno negro, se distingue facción y rol.

## Interfaz

Paneles de acero estampado, esquinas biseladas, líneas de 1 px ámbar y fondo `#26241F` al 92%. Sin glassmorphism, sin neón, sin degradados. El HUD vive en los bordes; el centro nunca se tapa. Minimapa abajo a la izquierda con curvas de nivel de las vetas. Selección: anillo amarillo propio, rojo enemigo, hueso neutral. Menú de construcción como catálogo de piezas, con costos en monoespaciada y tasas netas. Franja de alertas arriba, máximo tres.

## Tipografía

- Título: **Archivo Black** (OFL).
- HUD: **Barlow Condensed** (OFL).
- Números y telemetría: **IBM Plex Mono** (OFL), cifras tabulares.

Todas self-hosted en woff2. Mínimo 13 px a 1080p.

## Movimiento

- Cámara: paneo 150 ms ease-out, zoom 200 ms, giro 250 ms.
- Orugas: 0–40 km/h en 2,5 s; torreta 45°/s; caminante con zancada de 1,2 s. Nada gira instantáneo.
- Derrumbe de edificio: 400 ms más polvo; el wreck permanece 60–90 s.
- UI: 120 ms. Alertas a 2 Hz; con movimiento reducido, estáticas. Sin rebotes ni elásticos.

## Sonido

Música industrial de drone a 60–80 BPM con percusión metálica, en capas de exploración, combate y victoria; un motivo por facción. SFX: taladro con pitch según riqueza, golpe seco al agotarse la veta, crujido al recoger chatarra, alarma al cortar la red, cañón grave. Música −20 dB bajo los SFX; las alertas la bajan 6 dB. Todo evento económico tiene pantalla y sonido; sin sonido no hay evento. Solo síntesis original o CC0.

## Lo que el agente domina y lo que no

Domina máquinas, terreno, HUD y efectos. **No** humanoides, rostros, telas, orgánico, PBR fotorrealista ni estética cyberpunk. Si una pieza pide eso, se cambia la pieza, no el brief.

## Presupuesto y legibilidad

200 unidades a 60 fps en el hardware objetivo. ≤ 3.000 tris por unidad, un material más tinte de equipo por vertex color, atlas de 1024 por facción, LOD a 60 m y sombras solo dentro de 80 m. La legibilidad gana a la fidelidad.

## Referencia generada (2026-12-20)

`docs/referencia/keyart-e2.png` — 1536×832 (la API ajustó el pedido de 864), MiniMax H3 Image, 6 pasos. Validada contra este brief.
- **Acertado:** escala industrial, terrazas de mina, Helix amarilla a la izquierda y Óxido roja a la derecha, HUD solo en bordes.
- **Brecha a corregir:** la imagen salió más pintoresca que flat-shaded; faltan las curvas de nivel de la veta y las unidades necesitan un poco más de tamaño y contraste. El próximo pase sube el flat-shading y baja la bruma.

`docs/referencia/keyart-e2-v2.png` — 1536×832, misma corrida con el prompt de captura en juego. **Esta es la referencia visual vigente.**
- **Acertado:** flat-shading duro, paleta, siluetas de facción, full-bleed sin marco y HUD en los bordes. Es el look que se busca.
- **Brechas:** la cámara quedó en ~38–40°, más baja que los 52° del brief; la refinería y el pozo se leen chicos al lado de los tanques; la veta parece una losa negra en vez de un depósito con curvas de nivel; la facción Óxido muestra un solo rol (arácnidos).
- **Decisión:** v2 se usa como key art y referencia de dirección; la cámara de juego se mantiene en 52° para no perder lectura táctica. La próxima captura corrige escala de edificios y variedad de roles, no el estilo.

`docs/referencia/keyart-e2-v4-txt2img.png` y `keyart-e2-v5-s48.png` — pruebas de cámara alta generadas desde texto. v4 queda en ~55–60° y pierde el horizonte; v5 en ~48° y convierte la veta en una trinchera lineal. Ninguna reemplaza a v2 como key art, pero v4 sirve como referencia de lectura de juego y v5 como prueba de la veta con grilla. `comparativa-e2.png` junta las tres.

**Lección de herramienta:** en MiniMax H3, `edit_image` conserva la geometría de la imagen de origen; a fuerza 0,55 y 0,8 el encuadre no se movió. Para cambiar cámara o escala hay que usar `generate_image` desde texto, y aun así el control del ángulo es grueso. La cámara exacta de 52° se fija en el motor, no en la imagen.

## Primer corte (E3)

Un mapa 1v1, Helix contra Óxido, tres vetas por jugador, pozo + repetidora + refinería, cuatro tipos de unidad y HUD con tasas netas. Se gana destruyendo la Forja. Sin campaña y sin Coro hasta que el bucle económico esté probado a mano.
