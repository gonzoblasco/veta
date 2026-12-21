extends Node

# E9 captures of the selection card and of a building site
# (docs/capturas/e9-card-*.png, e9-obra.png). Windowed only: headless has no
# framebuffer and this scene refuses to write a black PNG.
#
#   godot --path . --scene res://scenes/capture_e9_card.tscn

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 10
const OUT_DIR := "res://docs/capturas/"

var main = null

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: E9 captures need a windowed renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return
	DisplayServer.window_set_size(WINDOW_SIZE)
	get_window().size = WINDOW_SIZE
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_frame(Vector3(-33, 0, 6), 34.0)

	var tank = main.get_node("World/PlayerTank")
	var explorer = main.get_node("World/PlayerExplorer")
	var artillery = main.get_node("World/PlayerArtillery")

	# 1. One unit, hurt, so the bar is not a full strip.
	tank.current_health = 140
	main.selection.select_units([tank])
	await _shoot("e9-card-unit.png")

	# 2. Several units.
	main.selection.select_units([tank, explorer, artillery])
	await _shoot("e9-card-group.png")

	# 3. Own drill, finished.
	var drill = null
	for s in main.build_manager.structures:
		if is_instance_valid(s) and s.has_method("is_drill") and s.is_drill() and s.team == 0:
			drill = s
			break
	main.selection.select_structure(drill)
	await _shoot("e9-card-structure.png")

	# 4. A building site: new drill on the south vein, 62% done.
	_frame(Vector3(-30, 0, 18), 30.0)
	var check: Dictionary = main.build_manager.place_structure_checked(0, Vector3(-30, 0, 24), 0)
	if not check.get("ok", false):
		printerr("ERROR: could not place the site: %s" % str(check.get("reason", "")))
		get_tree().quit(4)
		return
	var site = check["structure"]
	# The site is on the edge of the explored area; park the scout next to it and
	# force one fog pass so the shot shows the site in the open, not dimmed.
	explorer.global_position = Vector3(-26, 0, 20)
	if main.fog != null:
		main.fog.force_update()
	site.build_progress = site.build_time * 0.62
	main.selection.select_structure(site)
	await _shoot("e9-obra.png")
	print("E9 site: %s fraction %.2f alert '%s' card '%s / %s'" % [
		str(site.name), site.build_fraction(), main._hud_alert.text,
		main.selection_card.title_label.text, main.selection_card.stats_label.text])
	get_tree().quit(0)

func _frame(focus: Vector3, height: float) -> void:
	var cam = main.get_node_or_null("Camera")
	if cam != null:
		cam.height = height
		cam.set_focus(focus)
		cam.apply_view()

func _shoot(file_name: String) -> void:
	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame
	main._refresh_hud()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("ERROR: viewport texture returned no image")
		get_tree().quit(3)
		return
	var path := ProjectSettings.globalize_path(OUT_DIR + file_name)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if image.save_png(path) != OK:
		printerr("ERROR: save_png failed at %s" % path)
		get_tree().quit(3)
		return
	print("E9 capture written: %s" % path)
