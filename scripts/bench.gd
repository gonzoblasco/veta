extends Node

# E8 measurement bench (G13, G16). Runs the real world (main.tscn) with N units
# for N = 50, 100 and 200, half own and half enemy, and:
#   - orders every unit to move and keeps them moving back and forth for the
#     whole window, so the load is steady: fps average and 1% low;
#   - measures order latency: from the order call to the first physics frame in
#     which the unit has actually moved (100 orders per N);
#   - writes docs/medidas/e8-bench.md with the raw table and the hardware read
#     at runtime (chip, RAM, renderer, Godot version).
#
# It needs a renderer, so run it windowed. Headless has no framebuffer: the
# bench refuses with exit code 2, like capture.tscn.
#
#   godot --path . --scene res://scenes/bench.tscn
#
# A short run only checks that it works; it does not write the report:
#   godot --path . --scene res://scenes/bench.tscn -- --duration=3
#
# Vsync: by default the window keeps the project's vsync. `-- --vsync=off` turns
# vsync off and removes the max_fps cap, so the numbers show what the machine
# can do instead of the monitor's refresh rate. Each mode writes its block to
# RAW_PATH; the report shows one table per mode, labelled with the vsync mode
# read at runtime. Run both modes to fill the report:
#   godot --path . --scene res://scenes/bench.tscn
#   godot --path . --scene res://scenes/bench.tscn -- --vsync=off
#
# Limits the report states: the latency is game-side only (no audio driver, no
# monitor). There is no audio hook for orders in the slice, so audio latency is
# not measured. Enemy AI waves are disabled so the population stays at N.

const MAIN_SCENE = preload("res://scenes/main.tscn")
const SIZES := [50, 100, 200]
const DEFAULT_DURATION := 20.0
const WARMUP_FRAMES := 60
const LATENCY_ORDERS := 100
const LATENCY_MAX_FRAMES := 120
const LEG_DISTANCE := 86.0
const OUTPUT_DIR := "res://docs/medidas"
const OUTPUT_PATH := "res://docs/medidas/e8-bench.md"
const RAW_PATH := "res://docs/medidas/e8-bench-raw.json"
const VSYNC_MODES := ["on", "off"]
const UNIT_TYPE := "explorer"
# DisplayServer.VSyncMode, in enum order.
const VSYNC_NAMES := ["disabled", "enabled", "adaptive", "mailbox"]

var duration: float = DEFAULT_DURATION
var vsync_arg: String = "on"

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: the bench needs a renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return
	duration = _parse_duration()
	vsync_arg = _parse_vsync()
	if vsync_arg == "":
		printerr("ERROR: --vsync takes on or off.")
		get_tree().quit(2)
		return
	if vsync_arg == "off":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	_run()

func _parse_duration() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--duration="):
			return maxf(float(arg.trim_prefix("--duration=")), 0.5)
	return DEFAULT_DURATION

# "on" keeps the project vsync; "off" disables it. Anything else is "" (refused).
func _parse_vsync() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--vsync="):
			var value := arg.trim_prefix("--vsync=")
			return value if value in VSYNC_MODES else ""
	return "on"

func _run() -> void:
	var env := _environment()
	var rows: Array = []
	for n in SIZES:
		print("BENCH: N=%d, window %.1f s" % [n, duration])
		rows.append(await _run_size(n))
	if duration == DEFAULT_DURATION:
		_write_report(env, rows)
	else:
		print("BENCH: smoke run (%.1f s): report not written" % duration)
	for row in rows:
		print("BENCH RESULT: %s" % str(row))
	get_tree().quit(0)

# --- one population size ---------------------------------------------------

func _run_size(n: int) -> Dictionary:
	var main = MAIN_SCENE.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().physics_frame
	# No enemy waves: the population stays at N for the whole run.
	main.enemy_ai.set_process(false)

	# Drop the slice's starting squads so the total population is exactly N.
	for u in get_tree().get_nodes_in_group("unit"):
		if main.world.is_ancestor_of(u):
			u.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	var own_homes := _home_positions(0, n / 2)
	var enemy_homes := _home_positions(1, n - n / 2)
	var own: Array = []
	var enemy: Array = []
	for i in range(own_homes.size()):
		own.append(main._spawn_unit(UNIT_TYPE, 0, own_homes[i], "BenchOwn%d" % i))
	for i in range(enemy_homes.size()):
		enemy.append(main._spawn_unit(UNIT_TYPE, 1, enemy_homes[i], "BenchEnemy%d" % i))
	for i in range(5):
		await get_tree().physics_frame

	var all: Array = own + enemy
	# Each unit shuttles between its home and a point LEG_DISTANCE further along z.
	var legs := {}
	for i in range(all.size()):
		var home: Vector3 = (own_homes + enemy_homes)[i]
		var far := home + Vector3(0, 0, LEG_DISTANCE)
		legs[all[i]] = [far, home]
		all[i].move_to(far)

	var window: Dictionary = await _measure_window(all, legs)
	var latency: Dictionary = await _measure_latency(main, own)

	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	return {
		"n": n,
		"own": own.size(),
		"enemy": enemy.size(),
		"window_s": snappedf(window["seconds"], 0.01),
		"frames": window["frames"],
		"fps_avg": snappedf(window["fps_avg"], 0.1),
		"fps_p1": snappedf(window["fps_p1"], 0.1),
		"frame_p99_ms": snappedf(window["p99_ms"], 0.01),
		"frame_worst_ms": snappedf(window["worst_ms"], 0.01),
		"reorders": window["reorders"],
		"lat_ok": latency["ok"],
		"lat_p50_ms": snappedf(latency["p50_ms"], 0.01),
		"lat_p95_ms": snappedf(latency["p95_ms"], 0.01),
		"lat_p50_frames": latency["p50_frames"],
		"lat_p95_frames": latency["p95_frames"],
	}

# Spreads count units over the team's start zone: own x in -58..-46, enemy the
# mirror; z in -56..-30. 7 columns x 16 rows = 112 slots, enough for 100 per side.
func _home_positions(team: int, count: int) -> Array:
	var points: Array = []
	for i in range(count):
		var col := i % 7
		var row := i / 7
		var x := -58.0 + float(col) * 2.0
		var z := -56.0 + float(row) * (26.0 / 15.0)
		if team == 1:
			x = -x
		points.append(Vector3(x, 0, z))
	return points

# Keeps every unit moving for `duration` seconds: when a unit arrives it turns
# back. Frame times come from the real clock between process frames.
func _measure_window(all: Array, legs: Dictionary) -> Dictionary:  # coroutine
	var frame_ms: Array = []
	var reorders := 0
	var start_us := Time.get_ticks_usec()
	var last_us := start_us
	var elapsed := 0.0
	while elapsed < duration:
		await get_tree().process_frame
		var now_us := Time.get_ticks_usec()
		frame_ms.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		elapsed = float(now_us - start_us) / 1.0e6
		for u in all:
			if is_instance_valid(u) and not u.has_move_target:
				var pair: Array = legs[u]
				pair.reverse()
				u.move_to(pair[0])
				reorders += 1

	var samples: Array = frame_ms.slice(mini(WARMUP_FRAMES, frame_ms.size()))
	var total_ms := 0.0
	var worst := 0.0
	for ms in samples:
		total_ms += ms
		worst = maxf(worst, ms)
	var sorted := samples.duplicate()
	sorted.sort()
	var p99_ms: float = sorted[mini(int(ceilf(0.99 * float(sorted.size()))) - 1, sorted.size() - 1)] if not sorted.is_empty() else 0.0
	var fps_avg := float(samples.size()) / (total_ms / 1000.0) if total_ms > 0.0 else 0.0
	var fps_p1 := 1000.0 / p99_ms if p99_ms > 0.0 else 0.0
	return {
		"seconds": elapsed,
		"frames": samples.size(),
		"fps_avg": fps_avg,
		"fps_p1": fps_p1,
		"p99_ms": p99_ms,
		"worst_ms": worst,
		"reorders": reorders,
	}

# Latency of a single order. Every unit is stopped first, so each order starts
# from rest and the first physical displacement is the measured event.
func _measure_latency(main, own: Array) -> Dictionary:  # coroutine
	for u in own:
		if is_instance_valid(u):
			u.move_to(u.global_position)
	var settle := 0
	while settle < 600 and _any_moving(own):
		await get_tree().physics_frame
		settle += 1

	var ms_samples: Array = []
	var frame_samples: Array = []
	var ok := 0
	for k in range(LATENCY_ORDERS):
		var u = own[k % own.size()]
		var start_pos: Vector3 = u.global_position
		var dest := start_pos + Vector3(3.0, 0.0, 0.0)
		main.selection.select_units([u])
		var t0 := Time.get_ticks_usec()
		main.selection.order_move(dest)
		var frames := 0
		var moved := false
		while frames < LATENCY_MAX_FRAMES:
			await get_tree().physics_frame
			frames += 1
			if u.global_position.distance_to(start_pos) > 0.01:
				moved = true
				break
		if moved:
			ok += 1
			ms_samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			frame_samples.append(frames)
		# Stop the unit again so the next order starts from rest.
		u.move_to(u.global_position)
		var wait := 0
		while u.has_move_target and wait < LATENCY_MAX_FRAMES:
			await get_tree().physics_frame
			wait += 1
	main.selection.select_units([])

	ms_samples.sort()
	frame_samples.sort()
	return {
		"ok": "%d/%d" % [ok, LATENCY_ORDERS],
		"p50_ms": _percentile(ms_samples, 0.50),
		"p95_ms": _percentile(ms_samples, 0.95),
		"p50_frames": _percentile(frame_samples, 0.50),
		"p95_frames": _percentile(frame_samples, 0.95),
	}

func _any_moving(units: Array) -> bool:
	for u in units:
		if is_instance_valid(u) and u.has_move_target:
			return true
	return false

static func _percentile(sorted: Array, q: float) -> float:
	if sorted.is_empty():
		return 0.0
	var idx := clampi(int(ceilf(q * float(sorted.size()))) - 1, 0, sorted.size() - 1)
	return float(sorted[idx])

# --- hardware and runtime read ---------------------------------------------

func _environment() -> Dictionary:
	var ram_bytes := _sysctl("hw.memsize")
	var ram_gb := "no disponible"
	if ram_bytes.is_valid_int():
		ram_gb = "%d GB" % int(round(float(ram_bytes) / 1073741824.0))
	return {
		"chip": _sysctl("machdep.cpu.brand_string"),
		"model": _sysctl("hw.model"),
		"ram": ram_gb,
		"os": "%s %s" % [OS.get_name(), OS.get_version()],
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"display": DisplayServer.get_name(),
		"vsync": VSYNC_NAMES[DisplayServer.window_get_vsync_mode()],
		"refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"window": "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"max_fps": Engine.max_fps,
		"physics_tps": Engine.physics_ticks_per_second,
		"audio_driver": AudioServer.get_driver_name(),
	}

func _sysctl(key: String) -> String:
	var out: Array = []
	var code := OS.execute("/usr/sbin/sysctl", PackedStringArray(["-n", key]), out, true)
	if code != 0 or out.is_empty():
		return "no disponible"
	return String(out[0]).strip_edges()

# --- report -----------------------------------------------------------------

func _load_raw() -> Dictionary:
	if not FileAccess.file_exists(RAW_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(RAW_PATH))
	return parsed if parsed is Dictionary else {}

func _save_raw(raw: Dictionary) -> void:
	var f := FileAccess.open(RAW_PATH, FileAccess.WRITE)
	if f == null:
		printerr("ERROR: cannot write %s (error %d)" % [RAW_PATH, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(raw, "  ") + "\n")
	f.close()

func _write_report(env: Dictionary, rows: Array) -> void:
	var raw := _load_raw()
	raw[vsync_arg] = {"env": env, "rows": rows, "duration": duration}
	_save_raw(raw)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var f := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if f == null:
		printerr("ERROR: cannot write %s (error %d)" % [OUTPUT_PATH, FileAccess.get_open_error()])
		return
	var first_env: Dictionary = env
	for mode in VSYNC_MODES:
		if raw.has(mode):
			first_env = raw[mode]["env"]
			break
	var lines: PackedStringArray = []
	lines.append("# E8 — Banco de medición (bench.tscn)")
	lines.append("")
	lines.append("Generado por `scenes/bench.tscn` con `scripts/bench.gd`. Comandos (una corrida por modo):")
	lines.append("")
	lines.append("```bash")
	lines.append("godot --path . --scene res://scenes/bench.tscn")
	lines.append("godot --path . --scene res://scenes/bench.tscn -- --vsync=off")
	lines.append("```")
	lines.append("")
	lines.append("Los datos crudos de cada modo están en `docs/medidas/e8-bench-raw.json`.")
	lines.append("")
	lines.append("## Hardware y entorno (leído en runtime)")
	lines.append("")
	lines.append("| Campo | Valor |")
	lines.append("|---|---|")
	lines.append("| Chip | %s |" % first_env["chip"])
	lines.append("| Modelo (hw.model) | %s |" % first_env["model"])
	lines.append("| RAM | %s |" % first_env["ram"])
	lines.append("| SO | %s |" % first_env["os"])
	lines.append("| Godot | %s |" % first_env["godot"])
	lines.append("| Renderer | %s |" % first_env["renderer"])
	lines.append("| Driver de render | %s |" % first_env["driver"])
	lines.append("| Display driver | %s |" % first_env["display"])
	lines.append("| Refresco de pantalla | %s Hz |" % str(first_env["refresh_hz"]))
	lines.append("| Driver de audio | %s |" % first_env["audio_driver"])
	lines.append("")
	lines.append("## Tablas crudas")
	lines.append("")
	for mode in VSYNC_MODES:
		if raw.has(mode):
			_append_mode_table(lines, mode, raw[mode])
	lines.append("## Definiciones")
	lines.append("")
	lines.append("- **fps promedio:** frames medidos divididos por el tiempo real de la ventana, descartando los primeros %d frames (calentamiento)." % WARMUP_FRAMES)
	lines.append("- **fps p1 (1% peor):** 1000 / percentil 99 del tiempo de frame, es decir, el fps que no supera el 99% de los frames.")
	lines.append("- **Latencia de orden:** desde la llamada a `selection.order_move` hasta el primer frame de física en que la unidad cambió de posición más de 1 cm. Se mide sobre %d órdenes por N, cada una sobre una unidad en reposo." % LATENCY_ORDERS)
	lines.append("")
	lines.append("## Limitaciones")
	lines.append("")
	lines.append("- La latencia es solo del lado del juego: no incluye la latencia del driver de audio ni del monitor.")
	lines.append("- No hay hook de audio para órdenes en el slice: ningún sonido se dispara al dar una orden de movimiento. La latencia de audio de órdenes no se mide.")
	lines.append("- La orden entra por `selection.order_move`, la misma función que el clic derecho usa para mover. No se mide el ray del clic.")
	lines.append("- El fps es la cadencia del bucle principal (`process_frame`), no frames presentados en pantalla. Con vsync se esperaría un tope en la frecuencia de refresco; ese tope no siempre se observa en esta medida. La tabla sin vsync no tiene tope y es la que mide la capacidad de la máquina.")
	lines.append("- Escenario sin combate y sin oleadas: el costo de combate no está incluido.")
	lines.append("- Las unidades son `%s`; otros tipos tienen otro costo." % UNIT_TYPE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("BENCH: report written to %s" % ProjectSettings.globalize_path(OUTPUT_PATH))

func _append_mode_table(lines: PackedStringArray, mode: String, entry: Dictionary) -> void:
	var e: Dictionary = entry["env"]
	var rows: Array = entry["rows"]
	var title := "### Con vsync (`--vsync=on`)" if mode == "on" else "### Sin vsync (`--vsync=off`)"
	lines.append(title)
	lines.append("")
	lines.append("Modo de vsync leído en runtime: **%s**. max_fps: %d (0 = sin tope). Ventana %s, física %d tps. Ventana de %.0f s por N, unidad `%s`, mitad propias y mitad enemigas, sin combate ni oleadas." % [
		e["vsync"], int(e["max_fps"]), e["window"], int(e["physics_tps"]), float(entry["duration"]), UNIT_TYPE])
	lines.append("")
	lines.append("| N total | propias / enemigas | ventana (s) | frames medidos | fps promedio | fps p1 (1% peor) | frame p99 (ms) | frame peor (ms) | órdenes ida/vuelta | órdenes medidas | latencia p50 (ms) | latencia p95 (ms) | p50 (frames) | p95 (frames) |")
	lines.append("|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
	for r in rows:
		lines.append("| %d | %d / %d | %s | %d | %s | %s | %s | %s | %d | %s | %s | %s | %s | %s |" % [
			int(r["n"]), int(r["own"]), int(r["enemy"]), str(r["window_s"]), int(r["frames"]),
			str(r["fps_avg"]), str(r["fps_p1"]), str(r["frame_p99_ms"]), str(r["frame_worst_ms"]),
			int(r["reorders"]), r["lat_ok"], str(r["lat_p50_ms"]), str(r["lat_p95_ms"]),
			str(r["lat_p50_frames"]), str(r["lat_p95_frames"])])
	lines.append("")
