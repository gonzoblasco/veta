extends Node

# E7 menu capture. Instantiates the real shell (not a mock), skips the intro the
# same way a player does and saves the main menu at 1600x900.
#
#   godot --path . --scene res://scenes/capture_menu.tscn
#   godot --path . --scene res://scenes/capture_menu.tscn --rendering-driver opengl3
#
# Headless has no framebuffer, so the scene refuses to write a black PNG there.

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 12
const OUTPUT_PATH := "res://docs/capturas/e7-menu.png"

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: capture needs a windowed renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return

	DisplayServer.window_set_size(WINDOW_SIZE)
	get_window().size = WINDOW_SIZE

	var app = load("res://scenes/app.tscn").instantiate()
	add_child(app)
	# Real flow: the intro is dismissed exactly as the first click would.
	app.dismiss_intro()
	if app.screen_name() != "menu":
		printerr("ERROR: shell did not reach the main menu (screen=%s)" % app.screen_name())
		get_tree().quit(3)
		return

	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("ERROR: viewport texture returned no image")
		get_tree().quit(3)
		return

	if image.get_width() != WINDOW_SIZE.x or image.get_height() != WINDOW_SIZE.y:
		printerr("ERROR: capture is %dx%d, expected %dx%d" % [
			image.get_width(), image.get_height(), WINDOW_SIZE.x, WINDOW_SIZE.y])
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
	print("Menu: screen=%s, start_menu_item=%s, world=%s" % [
		app.screen_name(),
		app.start_button.text if app.start_button != null else "missing",
		"present" if app.main != null else "absent"])
	app.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)
