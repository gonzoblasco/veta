extends Node

# E9 captures (docs/capturas/e9-*.png). Windowed only: headless has no
# framebuffer and this scene refuses to write a black PNG, like the E4 and E7
# captures.
#
#   godot --path . --scene res://scenes/capture_e9.tscn
#
# Shot "contact": every unit type alone on the ground, top-down orthographic,
# with its contact radius drawn as a thin amber ring. The ring is how the E9
# radii are confirmed against the drawn body (see scripts/unit.gd CONTACT_RADIUS).

const WINDOW_SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 8
const OUTPUT_PATH := "res://docs/capturas/e9-contact-radius.png"
const RING_COLOR := Color("#D9A21B")
const TYPES := ["explorer", "tank", "artillery", "constructor"]
const SCENES := {
	"explorer": "res://units/explorer.tscn",
	"tank": "res://units/tank.tscn",
	"artillery": "res://units/artillery.tscn",
	"constructor": "res://units/constructor.tscn",
}

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ERROR: E9 captures need a windowed renderer; headless has no framebuffer. Run without --headless.")
		get_tree().quit(2)
		return
	DisplayServer.window_set_size(WINDOW_SIZE)
	get_window().size = WINDOW_SIZE
	_build_stage()
	await _shoot_contact()

func _build_stage() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#C9B79A")
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 16.0
	cam.position = Vector3(0, 30, 0)
	add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3(0, 0, -1))
	cam.current = true

func _shoot_contact() -> void:
	var x := -7.5
	for unit_type in TYPES:
		var unit = load(SCENES[unit_type]).instantiate()
		unit.team = 0
		unit.name = "Shot_" + unit_type
		add_child(unit)
		unit.global_position = Vector3(x, 0, 0)
		x += 5.0
		_add_ring(unit.global_position, unit.contact_radius())
		print("E9 contact: %s radius %.2f m (body width from _build_visual)" % [unit_type, unit.contact_radius()])
	for i in range(SETTLE_FRAMES):
		await get_tree().process_frame
	var image: Image = get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("ERROR: viewport texture returned no image")
		get_tree().quit(3)
		return
	var absolute_path := ProjectSettings.globalize_path(OUTPUT_PATH)
	DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())
	var err := image.save_png(absolute_path)
	if err != OK:
		printerr("ERROR: save_png failed with code %d at %s" % [err, absolute_path])
		get_tree().quit(3)
		return
	print("E9 capture written to %s" % absolute_path)
	get_tree().quit(0)

func _add_ring(center: Vector3, radius: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.04
	torus.outer_radius = radius + 0.04
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = RING_COLOR
	ring.material_override = mat
	ring.position = Vector3(center.x, 0.03, center.z)
	add_child(ring)
