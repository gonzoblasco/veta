extends Node

# Screenshot scene for the E3 slice.
#
# Headless Godot has no renderer, so this scene refuses to write a PNG in that
# mode instead of saving a black frame. Run it windowed:
#
#   godot --path . --scene res://scenes/capture.tscn
#   godot --path . --scene res://scenes/capture.tscn --rendering-driver opengl3
#
# It frames the whole 1v1 map (max zoom, focus on the central pit), waits a few
# frames for the HUD layout, saves docs/capturas/e3-01.png and quits.

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 12
const OUTPUT_PATH := "res://docs/capturas/e3-01.png"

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
		cam.height = 90.0
		cam.fov = 45.0
		cam.set_focus(Vector3.ZERO)
		cam.apply_view()

	# Show the starting squad selected: selection rings and the selection
	# readout are part of the slice and should appear in the shot.
	var squad: Array = []
	for unit in get_tree().get_nodes_in_group("unit"):
		if is_instance_valid(unit) and unit.team == 0 and String(unit.name).begins_with("Player"):
			squad.append(unit)
	if main.selection != null and not squad.is_empty():
		main.selection.select_units(squad)

	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame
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
	get_tree().quit(0)
