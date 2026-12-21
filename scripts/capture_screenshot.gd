extends Node

# Screenshot scene for the E4 slice (fog of war + minimap).
#
# Headless Godot has no renderer, so this scene refuses to write a PNG in that
# mode instead of saving a black frame. Run it windowed:
#
#   godot --path . --scene res://scenes/capture.tscn
#   godot --path . --scene res://scenes/capture.tscn --rendering-driver opengl3
#
# It frames the whole 1v1 map (max zoom, focus on the central pit), forces one
# fog pass so the unexplored east side is dark, waits a few frames for the HUD
# layout, saves docs/capturas/e4-01.png and quits.

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 12
const OUTPUT_PATH := "res://docs/capturas/e4-01.png"

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: capture needs a windowed renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return

	DisplayServer.window_set_size(WINDOW_SIZE)
	get_window().size = WINDOW_SIZE

	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

	# Wide framing: maximum zoom and the pit in the centre so both bases read.
	var cam = main.get_node_or_null("Camera")
	if cam != null:
		cam.height = 66.0
		cam.set_focus(Vector3(-18, 0, 3))
		cam.apply_view()

	# Real scout run: the explorer drives from the base to the pit rim and the
	# fog is stepped along the way (0.1 s per tick, the same pass the 5 Hz timer
	# runs in game). The revealed corridor and the explored band behind the
	# scout are what that unit actually saw, not a painted overlay.
	var scout = main.get_node_or_null("World/PlayerExplorer")
	if scout != null:
		scout.set_physics_process(false)
		scout.move_to(Vector3(-10, 0, 6))
		var guard := 0
		while scout.has_move_target and guard < 400:
			scout._physics_process(0.1)
			if main.fog != null:
				main.fog.force_update()
			guard += 1
		scout.has_move_target = false

	# Show the starting squad selected: selection rings and the selection
	# readout are part of the slice and should appear in the shot.
	var squad: Array = []
	for unit in get_tree().get_nodes_in_group("unit"):
		if is_instance_valid(unit) and unit.team == 0 and String(unit.name).begins_with("Player"):
			squad.append(unit)
	if main.selection != null and not squad.is_empty():
		main.selection.select_units(squad)
		# The HUD refresh runs on a 0.25 s timer; force it so the shot never
		# catches the selection line one tick behind the rings.
		main._refresh_hud()

	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame

	# Deterministic fog: one pass with the starting squad, so the shot always
	# shows the three states (visible base, explored ring, unexplored east).
	if main.fog != null:
		main.fog.force_update()
	if main.minimap != null:
		main.minimap.refresh_now()

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("ERROR: viewport texture returned no image")
		get_tree().quit(3)
		return

	var absolute_path := ProjectSettings.globalize_path(OUTPUT_PATH)
	var dir_error := DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		printerr("ERROR: cannot create %s (code %d)" % [absolute_path.get_base_dir(), dir_error])
		get_tree().quit(3)
		return

	var err := image.save_png(absolute_path)
	if err != OK:
		printerr("ERROR: save_png failed with code %d at %s" % [err, absolute_path])
		get_tree().quit(3)
		return

	print("Screenshot saved: %s (%dx%d)" % [absolute_path, image.get_width(), image.get_height()])
	_report_minimap(main)
	get_tree().quit(0)

# Reads the minimap render target and counts distinct colours, so the capture
# log proves the panel is not an empty rectangle.
func _report_minimap(main) -> void:
	if main == null or main.minimap == null:
		print("Minimap: missing")
		return
	var texture: Texture2D = main.minimap.sub_viewport.get_texture()
	if texture == null:
		printerr("ERROR: minimap render target has no texture")
		return
	var mini_image: Image = texture.get_image()
	if mini_image == null or mini_image.is_empty():
		printerr("ERROR: minimap render target returned no image")
		return
	var colors := {}
	var step := 2
	for y in range(0, mini_image.get_height(), step):
		for x in range(0, mini_image.get_width(), step):
			colors[mini_image.get_pixel(x, y).to_rgba32()] = true
	print("Minimap: %dx%d, %d distinct colours, %d blips" % [
		mini_image.get_width(), mini_image.get_height(), colors.size(), main.minimap.blip_count()])
