# E8 — Banco de medición (bench.tscn)

Generado por `scenes/bench.tscn` con `scripts/bench.gd`. Comando:

```bash
godot --path . --scene res://scenes/bench.tscn
```

## Hardware y entorno (leído en runtime)

| Campo | Valor |
|---|---|
| Chip | Apple M4 |
| Modelo (hw.model) | Mac16,10 |
| RAM | 24 GB |
| SO | macOS 27.4.0 |
| Godot | 4.7.2-stable (official) |
| Renderer | forward_plus |
| Driver de render | metal |
| Display driver | macOS |
| Vsync (modo de ventana) | enabled |
| Refresco de pantalla | 100.0 Hz |
| Ventana | 1600x900 |
| max_fps / physics ticks | 0 / 60 |
| Driver de audio | CoreAudio |

## Tabla cruda

Ventana de 20 s por N, unidad `explorer`, mitad propias y mitad enemigas, sin combate ni oleadas.

| N total | propias / enemigas | ventana (s) | frames medidos | fps promedio | fps p1 (1% peor) | frame p99 (ms) | frame peor (ms) | órdenes ida/vuelta | órdenes medidas | latencia p50 (ms) | latencia p95 (ms) | p50 (frames) | p95 (frames) |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50 | 25 / 25 | 20.01 | 1940 | 99.9 | 74.8 | 13.37 | 20.1 | 50 | 100/100 | 19.23 | 21.37 | 1.0 | 1.0 |
| 100 | 50 / 50 | 20.0 | 1941 | 100.0 | 68.0 | 14.7 | 16.55 | 100 | 100/100 | 19.68 | 20.19 | 1.0 | 1.0 |
| 200 | 100 / 100 | 20.01 | 1941 | 99.9 | 46.5 | 21.48 | 22.06 | 200 | 100/100 | 19.77 | 20.28 | 1.0 | 1.0 |

## Definiciones

- **fps promedio:** frames medidos divididos por el tiempo real de la ventana, descartando los primeros 60 frames (calentamiento).
- **fps p1 (1% peor):** 1000 / percentil 99 del tiempo de frame, es decir, el fps que no supera el 99% de los frames.
- **Latencia de orden:** desde la llamada a `selection.order_move` hasta el primer frame de física en que la unidad cambió de posición más de 1 cm. Se mide sobre 100 órdenes por N, cada una sobre una unidad en reposo.

## Limitaciones

- La latencia es solo del lado del juego: no incluye la latencia del driver de audio ni del monitor.
- No hay hook de audio para órdenes en el slice: ningún sonido se dispara al dar una orden de movimiento. La latencia de audio de órdenes no se mide.
- La orden entra por `selection.order_move`, la misma función que el clic derecho usa para mover. No se mide el ray del clic.
- Con vsync activo, el fps no supera la frecuencia de refresco del monitor. Ver el modo de vsync arriba.
- Escenario sin combate y sin oleadas: el costo de combate no está incluido.
- Las unidades son `explorer`; otros tipos tienen otro costo.
