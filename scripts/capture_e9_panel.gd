extends Node

# E9 capture of the drill panel (G09) with a two-digit rate: docs/capturas/e9-panel-pozo.png.
# The player's drill is selected with its vein at 10.0 mena/s in network and a reserve
# of 1200, the widest values the panel shows. Windowed only: headless has no framebuffer.
#
#   godot --path . --scene res://scenes/capture_e9_panel.tscn

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 10
const OUT_FILE := "res://docs/capturas/e9-panel-pozo.png"

var main = null

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: the panel capture needs a windowed renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return
	DisplayServer.window_set_size(WINDOW_SIZE)
	get_window().size = WINDOW_SIZE
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var drill = null
	for s in main.build_manager.structures:
		if is_instance_valid(s) and s.has_method("is_drill") and s.is_drill() and s.team == 0:
			drill = s
			break
	if drill == null or drill.linked_vein == null:
		printerr("ERROR: no player drill with a vein in the world")
		get_tree().quit(4)
		return
	drill.linked_vein.extraction_rate = 10.0
	drill.linked_vein.reserve = 1200
	var cam = main.get_node_or_null("Camera")
	if cam != null:
		cam.height = 30.0
		cam.set_focus(drill.global_position)
		cam.apply_view()
	main.selection.select_structure(drill)
	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame
	main._refresh_hud()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var panel = main.drill_panel
	print("E9 panel: visible %s rate '%s' reserve '%s' time '%s' status '%s'" % [
		str(panel.visible), panel.rate_label.text, panel.reserve_label.text,
		panel.time_label.text, panel.status_label.text])
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("ERROR: viewport texture returned no image")
		get_tree().quit(3)
		return
	var path := ProjectSettings.globalize_path(OUT_FILE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if image.save_png(path) != OK:
		printerr("ERROR: save_png failed at %s" % path)
		get_tree().quit(3)
		return
	print("E9 panel capture written: %s" % path)
	get_tree().quit(0)
