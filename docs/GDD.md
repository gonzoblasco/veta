# VETA — Documento de Diseño (GDD)

| Campo | Valor |
|---|---|
| Género | RTS 3D en tiempo real, 1v1 y 2v2 |
| Destino | Propio: PC, repositorio open source (motor en ADR aparte) |
| Estado | Dirección de diseño v0.1; las cifras son de partida, no especificación |
| Inspiración | Total Annihilation: economía de flujo y ejércitos de robots. Inspiración, no clon |

## 1. Visión general

**VETA** es una guerra por el último filón accesible de un planeta excavado hasta el hueso. Dos o cuatro comandantes de máquinas compiten por vetas finitas: quien mejor las explota, las conecta y las defiende sostiene el ejército más largo. No hay aldeanos ni mercado; hay pozos, tendido eléctrico, refinerías y chatarra.

La partida dura 20–40 minutos, con cámara aérea y zoom, en mapas de escala industrial. Se empieza con una **Forja Madre** móvil, un explorador y un taladro. La primera decisión no es qué unidad construir, sino **qué veta reclamar y cómo conectarla**. El diferenciador: **la minería cambia el mapa**. Cada veta agotada deja una fosa que corta rutas y crea cuellos de botella; la guerra no se libra *por* los recursos, sino *con* el terreno que los recursos deforman. Público: jugadores de RTS clásico que quieren macroeconomía real y partidas explicables. Proyecto open source y *data-driven*, sin arte de terceros sin licencia.

## 2. Bucle central

1. **Explorar** vetas, respiraderos térmicos y ruinas.
2. **Reclamar** una veta con un pozo y conectarla a la red.
3. **Sostener** la economía: energía para extraer y construir, mena para producir.
4. **Producir** una composición que responda a lo que el enemigo mina.
5. **Combatir**; los restos quedan y alimentan la economía de chatarra.
6. **Expandir o morir**: las vetas se agotan y empujan la guerra al centro.

Victoria: destruir la Forja Madre enemiga o **Saturación** (controlar tres respiraderos profundos 10 minutos continuos). Derrota: perder la Forja o ceder la Saturación.

## 3. Facciones en guerra

| Facción | Quiénes son | Economía | Doctrina |
|---|---|---|---|
| **Consorcio Helix** | Herederos de las corporaciones mineras; obra pesada vuelta ejército | +40% por pozo, redes caras y lentas | Blindaje, asedio, fortificar vetas. Gana partidas largas |
| **Enjambre Óxido** | Robots de mantenimiento abandonados que aprendieron a replicarse | Sin base fija; taladros móviles y 100% en chatarra | Enjambre barato, golpes a la logística, reciclar al enemigo |
| **Coro Térmico** | Máquinas que migraron al manto y vuelven por el calor | Excedente de energía; las unidades la consumen | Escudos, láseres y movilidad por respiraderos |

Cada facción tiene 8–10 unidades en v1 con los mismos roles (explorador, extractor, transporte, línea, artillería, antiaéreo, constructor y una experimental); lo que cambia es cómo paga cada rol.

## 4. Lore

La Tierra ya no se extrae: se raspa. Durante el **Gran Vaciamiento**, consorcios autónomos convirtieron la corteza en una red de pozos y cintas que siguió funcionando después de que sus dueños desaparecieran. Nadie sabe si quedan personas. Quedan flotas con doctrina, contratos vencidos y una orden que nunca se canceló: *asegurar el suministro*.

Los vehículos no son adornos: son la civilización. Una excavadora es una casa, un carguero es una arteria y un acorazado de cadenas es una frontera. Las máquinas construyen a sus hijos en forjas móviles y los entierran en el mismo suelo que explotan. La guerra es una auditoría que no termina.

El **Coro Térmico** nació de robots de sondeo que bajaron demasiado y volvieron con otra frecuencia: no hablan, perforan. El **Enjambre Óxido** no tiene bandera, tiene hambre de piezas. El **Consorcio Helix** conserva planos, títulos de propiedad y la fe en que un filón bien administrado es una forma de paz. El conflicto no es noble: **el último filón no alcanza para todos**.

## 5. Recursos y economía

No hay comida, madera ni oro. Toda riqueza sale de **territorio** o de **violencia**.

| Recurso | Origen | Se gasta en | Regla que lo distingue |
|---|---|---|---|
| **Mena** | Vetas finitas; reserva visible | Unidades, estructuras, refinerías | Territorial y agotable: obliga a expandirse |
| **Energía** | Respiraderos, reactores, calor de refinerías | Extracción, construcción, escudos, armas | Flujo, no stock: vive en buffers y se corta si rompen la red |
| **Chatarra** | Restos procesados por recolectores | Producción de bajo costo | Agresiva: una escaramuza paga la siguiente ola |

- **La distancia cuesta.** Una veta lejos de la red pierde rendimiento; se recupera con repetidoras o fábricas de campo. Cortar una línea es una jugada.
- **La reserva se ve.** Al seleccionar un pozo, el HUD muestra reserva, tasa y tiempo de agotamiento.
- **Nada es gratis.** Ningún recurso nace de un contador pasivo sin territorio ni riesgo; la solar existe, pero es débil.
- **Los restos duran** 60–90 s; recolectarlos compite con avanzar.
- **La minería deforma:** cada veta agotada deja una fosa navegable.

## 6. Interfaz y controles

Controles estándar de RTS, todos remapeables: clic izquierdo y caja de selección, clic derecho para mover y atacar, modificador para *attack-move*, WASD o borde para desplazar, rueda para zoom y Ctrl+1–9 para grupos. El HUD responde una pregunta: **¿puedo sostener esta expansión?** Por eso muestra la tasa neta de mena y energía, no solo el total. La barra superior indica reservas y flujo; el panel de selección, orden y cola; el minimapa superpone vetas, redes y alertas. Cada evento económico tiene pantalla y sonido propio: el pozo que arranca, la veta que se agota, el recolector que muerde chatarra. Sin sonido no hay evento.

## 7. Pilares y criterios medibles

- **La economía es el mapa:** toda partida 1v1 se resuelve en 18–35 minutos con tres vetas iniciales por jugador.
- **Cada recurso cuenta una historia:** la chatarra de una escaramuza de 10 unidades financia al menos el 30% de la siguiente ola.
- **Nada oculto:** toda mina muestra reserva, tasa y agotamiento; toda derrota explica su causa en pantalla.
- **Respuesta inmediata:** cada orden produce animación y sonido en ≤150 ms; 60 fps con 200 unidades en el hardware objetivo declarado.
- **Se enseña jugando:** la primera misión encadena veta → red → fábrica → escaramuza → chatarra, sin tablero de reglas previo.

**Fuera de alcance (v1):** campaña ramificada, cuarta facción, editor de mapas y multijugador más allá de 2v2.
