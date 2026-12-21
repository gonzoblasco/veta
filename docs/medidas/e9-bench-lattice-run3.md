# E8 — Banco de medición (bench.tscn)

Generado por `scenes/bench.tscn` con `scripts/bench.gd`. Comandos (una corrida por modo):

```bash
godot --path . --scene res://scenes/bench.tscn
godot --path . --scene res://scenes/bench.tscn -- --vsync=off
```

Los datos crudos de cada modo están en `docs/medidas/e8-bench-raw.json`.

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
| Refresco de pantalla | 100.0 Hz |
| Driver de audio | CoreAudio |

## Tablas crudas

### Con vsync (`--vsync=on`)

Modo de vsync leído en runtime: **enabled**. max_fps: 0 (0 = sin tope). Ventana 1600x900, física 60 tps. Ventana de 20 s por N, unidad `explorer`, mitad propias y mitad enemigas, sin combate ni oleadas.

| N total | propias / enemigas | ventana (s) | frames medidos | fps promedio | fps p1 (1% peor) | frame p99 (ms) | frame peor (ms) | órdenes ida/vuelta | órdenes medidas | latencia p50 (ms) | latencia p95 (ms) | p50 (frames) | p95 (frames) |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50 | 25 / 25 | 20.0 | 8507 | 428.3 | 206.0 | 4.86 | 6.22 | 50 | 100/100 | 16.41 | 20.5 | 1.0 | 1.0 |
| 100 | 50 / 50 | 20.0 | 7632 | 384.5 | 159.1 | 6.29 | 8.95 | 100 | 100/100 | 16.18 | 19.92 | 1.0 | 1.0 |
| 200 | 100 / 100 | 20.0 | 3308 | 168.0 | 54.3 | 18.41 | 22.12 | 200 | 100/100 | 16.15 | 20.91 | 1.0 | 1.0 |

### Sin vsync (`--vsync=off`)

Modo de vsync leído en runtime: **disabled**. max_fps: 0 (0 = sin tope). Ventana 1600x900, física 60 tps. Ventana de 20 s por N, unidad `explorer`, mitad propias y mitad enemigas, sin combate ni oleadas.

| N total | propias / enemigas | ventana (s) | frames medidos | fps promedio | fps p1 (1% peor) | frame p99 (ms) | frame peor (ms) | órdenes ida/vuelta | órdenes medidas | latencia p50 (ms) | latencia p95 (ms) | p50 (frames) | p95 (frames) |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50 | 25 / 25 | 20.01 | 4791 | 246.7 | 77.2 | 12.95 | 20.61 | 50 | 100/100 | 16.59 | 27.27 | 1.0 | 1.0 |
| 100 | 50 / 50 | 20.0 | 4144 | 209.8 | 58.5 | 17.11 | 24.84 | 100 | 100/100 | 15.77 | 27.13 | 1.0 | 1.0 |
| 200 | 100 / 100 | 20.0 | 3296 | 167.8 | 61.2 | 16.35 | 26.12 | 200 | 100/100 | 14.15 | 23.37 | 1.0 | 1.0 |

## Definiciones

- **fps promedio:** frames medidos divididos por el tiempo real de la ventana, descartando los primeros 60 frames (calentamiento).
- **fps p1 (1% peor):** 1000 / percentil 99 del tiempo de frame, es decir, el fps que no supera el 99% de los frames.
- **Latencia de orden:** desde la llamada a `selection.order_move` hasta el primer frame de física en que la unidad cambió de posición más de 1 cm. Se mide sobre 100 órdenes por N, cada una sobre una unidad en reposo.

## Limitaciones

- La latencia es solo del lado del juego: no incluye la latencia del driver de audio ni del monitor.
- No hay hook de audio para órdenes en el slice: ningún sonido se dispara al dar una orden de movimiento. La latencia de audio de órdenes no se mide.
- La orden entra por `selection.order_move`, la misma función que el clic derecho usa para mover. No se mide el ray del clic.
- El fps es la cadencia del bucle principal (`process_frame`), no frames presentados en pantalla. Con vsync se esperaría un tope en la frecuencia de refresco; ese tope no siempre se observa en esta medida. La tabla sin vsync no tiene tope y es la que mide la capacidad de la máquina.
- Escenario sin combate y sin oleadas: el costo de combate no está incluido.
- Las unidades son `explorer`; otros tipos tienen otro costo.
