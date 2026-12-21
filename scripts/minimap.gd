extends Control

class_name Minimap

# Minimap for the E4 slice: 220x220 panel at the bottom right, above the build
# catalogue.
#
# The map itself is a second render of the same 3D world through an
# orthographic top-down camera inside a SubViewport, so terrain, veins and
# structures keep their real silhouettes. At 0.55 px per metre a tank is barely
# two pixels wide, so faction blips are drawn on top: crisp 2-7 px squares in
# Helix amber and Oxido rust, enemy blips only while their cell is visible.
# Click moves the RTS camera focus to the matching world point.

const SIZE := 220
const MAP_SIZE := 120.0
const REFRESH_HZ := 5.0
const BORDER := 1

const COLOR_BASALT := Color("#26241F")
# The panel sits over the battlefield render, so it needs to be darker than the
# basalt used by the HUD frames to separate the map from the ground behind it.
const COLOR_PANEL := Color("#14130F")
const COLOR_HELIX := Color("#D9A21B")
const COLOR_RUST := Color("#B04A2A")
const COLOR_CERAMIC := Color("#E9E3D6")
const COLOR_VEIN := Color("#B8892A")

var camera: Camera3D = null
var fog = null

var sub_viewport: SubViewport = null
var minimap_camera: Camera3D = null

var _blip_layer: BlipLayer = null
var _blips: Array = []
var _timer: float = 0.0

class BlipLayer extends Control:
	var blips: Array = []
	var focus := Vector2.ZERO
	var focus_valid := false

	func _draw() -> void:
		for blip in blips:
			var side: float = blip["size"]
			var pos: Vector2 = blip["pos"]
			draw_rect(Rect2(pos - Vector2(side, side) * 0.5, Vector2(side, side)), blip["color"], true)
		if focus_valid:
			var cross := Color(0.914, 0.890, 0.839, 0.85)
			draw_line(focus - Vector2(4, 0), focus + Vector2(4, 0), cross, 1.0)
			draw_line(focus - Vector2(0, 4), focus + Vector2(0, 4), cross, 1.0)
		# Thin amber frame, drawn last so the 3D render never covers it.
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0)), Color(0.851, 0.635, 0.106, 1.0), false, 1.0)

func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	refresh_now()

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0 / REFRESH_HZ
	refresh_now()

func _build() -> void:
	var frame := Panel.new()
	frame.name = "Frame"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = COLOR_HELIX
	style.set_border_width_all(BORDER)
	style.set_corner_radius_all(0)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)

	var container := SubViewportContainer.new()
	container.name = "MinimapView"
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.stretch = false
	add_child(container)

	sub_viewport = SubViewport.new()
	sub_viewport.name = "MinimapViewport"
	sub_viewport.size = Vector2i(SIZE, SIZE)
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_viewport.own_world_3d = false
	sub_viewport.audio_listener_enable_3d = false
	sub_viewport.gui_disable_input = true
	container.add_child(sub_viewport)

	minimap_camera = Camera3D.new()
	minimap_camera.name = "MinimapCamera"
	minimap_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	minimap_camera.size = MAP_SIZE
	minimap_camera.position = Vector3(0, 120, 0)
	minimap_camera.rotation_degrees = Vector3(-90, 0, 0)
	minimap_camera.near = 1.0
	minimap_camera.far = 400.0
	sub_viewport.add_child(minimap_camera)
	minimap_camera.current = true

	if is_inside_tree():
		sub_viewport.world_3d = get_viewport().world_3d

	_blip_layer = BlipLayer.new()
	_blip_layer.name = "Blips"
	_blip_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blip_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blip_layer)

# --- coordinates ----------------------------------------------------------

func world_to_minimap(world_pos: Vector3) -> Vector2:
	return Vector2(
		(world_pos.x / MAP_SIZE + 0.5) * float(SIZE),
		(world_pos.z / MAP_SIZE + 0.5) * float(SIZE))

func minimap_to_world(local: Vector2) -> Vector3:
	return Vector3(
		(local.x / float(SIZE) - 0.5) * MAP_SIZE,
		0.0,
		(local.y / float(SIZE) - 0.5) * MAP_SIZE)

# --- interaction ----------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		handle_click(event.position)
		accept_event()

func handle_click(local: Vector2) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	camera.set_focus(minimap_to_world(local))

# --- blips ----------------------------------------------------------------

func _team_color(team: int) -> Color:
	return COLOR_HELIX if team == 0 else COLOR_RUST

func _revealed(world_pos: Vector3) -> bool:
	if fog == null or not is_instance_valid(fog):
		return true
	return fog.is_explored_at(world_pos)

func _visible_to_player(node: Node3D) -> bool:
	if fog == null or not is_instance_valid(fog):
		return true
	if int(node.get("team")) == 0:
		return true
	return fog.is_visible_at(node.global_position)

func refresh_now() -> void:
	_build_blips()
	if _blip_layer == null:
		return
	_blip_layer.blips = _blips
	if camera != null and is_instance_valid(camera):
		_blip_layer.focus = world_to_minimap(camera.focus)
		_blip_layer.focus_valid = true
	else:
		_blip_layer.focus_valid = false
	_blip_layer.queue_redraw()

func _build_blips() -> void:
	_blips.clear()
	if not is_inside_tree():
		return
	for vein in get_tree().get_nodes_in_group("ore_vein"):
		if not is_instance_valid(vein) or not (vein is Node3D):
			continue
		var reserve: int = int(vein.get("reserve")) if vein.get("reserve") != null else 0
		if reserve <= 0 or not _revealed(vein.global_position):
			continue
		_blips.append({"kind": "vein", "pos": world_to_minimap(vein.global_position), "color": COLOR_VEIN, "size": 4.5})
	for forge in get_tree().get_nodes_in_group("forge"):
		if not is_instance_valid(forge) or not (forge is Node3D):
			continue
		if not _visible_to_player(forge):
			continue
		_blips.append({
			"kind": "forge",
			"pos": world_to_minimap(forge.global_position),
			"color": _team_color(int(forge.get("team"))),
			"size": 9.0,
		})
	for structure in get_tree().get_nodes_in_group("structure"):
		if not is_instance_valid(structure) or not (structure is Node3D):
			continue
		if not _visible_to_player(structure):
			continue
		_blips.append({
			"kind": "structure",
			"pos": world_to_minimap(structure.global_position),
			"color": _team_color(int(structure.get("team"))),
			"size": 5.0,
		})
	for unit in get_tree().get_nodes_in_group("unit"):
		if not is_instance_valid(unit) or not (unit is Node3D):
			continue
		var health: int = int(unit.get("current_health")) if unit.get("current_health") != null else 0
		if health <= 0 or not _visible_to_player(unit):
			continue
		_blips.append({
			"kind": "unit",
			"pos": world_to_minimap(unit.global_position),
			"color": _team_color(int(unit.get("team"))),
			"size": 3.2,
		})

func blips() -> Array:
	return _blips

func blip_count() -> int:
	return _blips.size()

func blip_kinds() -> Array:
	var kinds: Array = []
	for blip in _blips:
		if not kinds.has(blip["kind"]):
			kinds.append(blip["kind"])
	return kinds
