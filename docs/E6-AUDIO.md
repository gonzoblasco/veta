# E6 — Audio sintetizado

Objetivo: que el slice suene. Todo el audio se genera en código; no se agregan archivos ni samples de terceros.

## Sistema

- `AudioManager` como autoload con buses `Master`, `Music` y `SFX`.
- Síntesis a `AudioStreamWAV` en runtime (PCM 16-bit, 44.1 kHz): senos, cuadradas, ruido y envolventes.
- `M` mutea/desmutea; `+`/`-` bajan o suben el bus Master en pasos de 10%.
- Los loops llevan `loop_mode = LOOP_FORWARD` y `loop_end` correcto.

## Efectos

| Evento | Sonido |
|---|---|
| Clic de HUD / selección | tick corto, 40 ms |
| Construcción terminada | golpe metálico ascendente, 180 ms |
| Pozo extrayendo | loop grave con pulso, 1 s |
| Tanque disparando | cañón seco, 120 ms |
| Artillería disparando | disparo más grave y largo, 300 ms |
| Unidad destruida | explosión de ruido con caída, 400 ms |
| Oleada enemiga | alarma de dos tonos, 600 ms |
| Victoria | acorde ascendente, 1,2 s |
| Derrota | descenso grave, 1,4 s |

## Música

- Un loop industrial de 16 s, 60–80 BPM: drone grave, pulso metálico y ruido filtrado.
- Suena en el menú y en la partida; baja 6 dB durante alertas y pantallas de fin.
- Sin capas dinámicas ni temas por facción en este corte.

## Pruebas

- `AudioManager` existe y crea los tres buses.
- Se generan al menos 9 streams con datos no vacíos.
- Los loops tienen `loop_mode` y `loop_end` válidos.
- Reproducir un SFX no lanza error en headless.
- `M` cambia el mute del bus Master.
- Los 111 tests previos siguen pasando.

## Fuera de alcance

Audio posicional 3D, voces, música dinámica por capas, mezcla masterizada, ajustes de audio en menú.
