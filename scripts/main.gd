extends Node3D

# VETA E3 playable slice: terrain, two forges, economy, combat units, enemy
# waves, RTS camera, selection and a dynamic HUD. Everything is built from
# primitives in code so the slice has no external assets.
#
# HUD layout keeps the centre clear: resources and alerts top-left, wave clock
# top-right, selection and the build catalogue along the bottom edge.

const StructureScript = preload("res://scripts/structure.gd")
const EconomyScript = preload("res://scripts/economy.gd")
const BuildManagerScript = preload("res://scripts/build_manager.gd")
const ForgeScript = preload("res://scripts/forge.gd")
const OreVeinScript = preload("res://scripts/ore_vein.gd")
const EnemyAIScript = preload("res://scripts/enemy_ai.gd")
const SelectionScript = preload("res://scripts/selection.gd")

const UNIT_SCENES = {
	"explorer": preload("res://units/explorer.tscn"),
	"tank": preload("res://units/tank.tscn"),
	"artillery": preload("res://units/artillery.tscn"),
	"constructor": preload("res://units/constructor.tscn"),
}

const MAP_SIZE := 120.0
# Visual apron: the playable area is MAP_SIZE, the ground plane is larger so the
# map edge never cuts across the frame at maximum zoom.
const GROUND_SIZE := 300.0
const PIT_RADIUS := 14.0
const PIT_DEPTH := 0.9
const PLAYER_FORGE_POS := Vector3(-42, 0, 0)
const ENEMY_FORGE_POS := Vector3(42, 0, 0)
const PLAYER_VEIN_X := -30.0
const ENEMY_VEIN_X := 30.0
const VEIN_Z := [-24.0, 0.0, 24.0]
# Deterministic dressing so the map reads as a mine and not an empty plane.
const ROCK_SPOTS := [
	Vector3(-52, 0, 26), Vector3(-47, 0, -31), Vector3(-21, 0, 34),
	Vector3(17, 0, 36), Vector3(25, 0, -35), Vector3(53, 0, 21),
	Vector3(-9, 0, -41), Vector3(12, 0, 27),
]

const COLOR_BASALT := Color("#26241F")
const COLOR_LIMESTONE := Color("#C9B79A")
const COLOR_HELIX := Color("#D9A21B")
const COLOR_RUST := Color("#B04A2A")
const COLOR_CERAMIC := Color("#E9E3D6")
const COLOR_DANGER := Color("#D9432F")
const PANEL_BG := Color(0.149, 0.141, 0.122, 0.92)

const BUILD_LABELS := {
	StructureScript.Type.DRILL: "POZO",
	StructureScript.Type.RELAY: "REPETIDORA",
	StructureScript.Type.REFINERY: "REFINERIA",
	StructureScript.Type.SOLAR: "SOLAR",
}
const BUILD_ORDER := [
	StructureScript.Type.DRILL,
	StructureScript.Type.RELAY,
	StructureScript.Type.REFINERY,
	StructureScript.Type.SOLAR,
]

var economy
var enemy_economy
var build_manager
var world: Node3D
var player_forge
var enemy_forge
var enemy_ai
var selection
var camera = null

var _hud_ore: Label
var _hud_energy: Label
var _hud_alert: Label
var _hud_wave: Label
var _hud_selection: Label
var _hud_hint: Label
var _hint_panel: Panel
var _build_buttons: Dictionary = {}
var _hud_timer: float = 0.0
var _game_over: bool = false

var _placing_type: int = -1
var _ghost: MeshInstance3D = null
var _ghost_material: StandardMaterial3D = null
var _ghost_valid: bool = false
var _hint_timer: float = 0.0
var _alert_text: String = ""
var _alert_timer: float = 0.0

func _ready():
	_build_environment()

	world = Node3D.new()
	world.name = "World"
	add_child(world)

	economy = EconomyScript.new()
	economy.name = "Economy"
	add_child(economy)

	# The mirror base runs its own simplified pool so enemy structures never
	# pay for or feed the player's economy.
	enemy_economy = EconomyScript.new()
	enemy_economy.name = "EnemyEconomy"
	enemy_economy.ore = 300
	enemy_economy.energy = 200
	add_child(enemy_economy)

	build_manager = BuildManagerScript.new()
	build_manager.name = "BuildManager"
	build_manager.economy = economy
	build_manager.enemy_economy = enemy_economy
	build_manager.world = world
	add_child(build_manager)

	_build_terrain()

	player_forge = _create_forge(0, PLAYER_FORGE_POS, "PlayerForge")
	enemy_forge = _create_forge(1, ENEMY_FORGE_POS, "EnemyForge")
	player_forge.died.connect(_on_forge_died)
	enemy_forge.died.connect(_on_forge_died)

	_build_starting_economy()
	_spawn_starting_units()
	_setup_camera()
	_setup_enemy_ai()
	_setup_selection()
	_build_hud()

	print("VETA E3 slice ready: map %.0fx%.0f, player forge %s, enemy forge %s" % [
		MAP_SIZE, MAP_SIZE, str(PLAYER_FORGE_POS), str(ENEMY_FORGE_POS)])

func _process(delta: float) -> void:
	if _game_over:
		return
	build_manager.tick(delta)
	if _placing_type >= 0:
		_update_ghost(get_viewport().get_mouse_position())
	_hint_timer = maxf(_hint_timer - delta, 0.0)
	_alert_timer = maxf(_alert_timer - delta, 0.0)
	if _hint_timer <= 0.0 and _hud_hint != null:
		if _placing_type >= 0:
			_hud_hint.text = _placement_instruction()
		elif _hud_hint.text != "":
			_hud_hint.text = ""
			if _hint_panel != null:
				_hint_panel.visible = false
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		_refresh_hud()

# --- world ---------------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COLOR_BASALT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = COLOR_LIMESTONE
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := get_node_or_null("DirectionalLight")
	if sun is DirectionalLight3D:
		sun.rotation_degrees = Vector3(-55, -35, 0)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 140.0

func _build_terrain() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	ground.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = COLOR_LIMESTONE
	ground_mat.roughness = 1.0
	ground_mat.metallic = 0.0
	ground.material_override = ground_mat
	world.add_child(ground)

	# Invisible pickable slab: right-click orders and building placement need a
	# surface to ray against even where the visual plane has no collider.
	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundBody"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 0
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(GROUND_SIZE, 0.2, GROUND_SIZE)
	ground_shape.shape = ground_box
	ground_shape.position.y = -0.1
	ground_body.add_child(ground_shape)
	world.add_child(ground_body)

	# Central pit: a dark shallow depression with a basalt rim.
	var pit := MeshInstance3D.new()
	pit.name = "CentralPit"
	var pit_mesh := CylinderMesh.new()
	pit_mesh.top_radius = PIT_RADIUS
	pit_mesh.bottom_radius = PIT_RADIUS * 0.7
	pit_mesh.height = PIT_DEPTH
	pit_mesh.radial_segments = 24
	pit.mesh = pit_mesh
	var pit_mat := StandardMaterial3D.new()
	pit_mat.albedo_color = COLOR_BASALT
	pit_mat.roughness = 1.0
	pit.material_override = pit_mat
	# Lift the dark disc a hair above the plane: coplanar tops z-fight, and a
	# sunken cylinder would simply be hidden under the ground.
	pit.position = Vector3(0, -PIT_DEPTH * 0.5 + 0.02, 0)
	world.add_child(pit)

	var rim := MeshInstance3D.new()
	rim.name = "PitRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = PIT_RADIUS - 0.6
	rim_mesh.outer_radius = PIT_RADIUS + 1.4
	rim_mesh.rings = 32
	rim_mesh.ring_segments = 8
	rim.mesh = rim_mesh
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#9C8C74")
	rim_mat.roughness = 1.0
	rim.material_override = rim_mat
	rim.position = Vector3(0, 0.1, 0)
	world.add_child(rim)

	# Inner bench: a darker disc inside the pit reads as depth without carving
	# the ground mesh.
	var bench := MeshInstance3D.new()
	bench.name = "PitBench"
	var bench_mesh := CylinderMesh.new()
	bench_mesh.top_radius = 8.5
	bench_mesh.bottom_radius = 8.5
	bench_mesh.height = 0.02
	bench_mesh.radial_segments = 24
	bench.mesh = bench_mesh
	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color("#1B1A17")
	bench_mat.roughness = 1.0
	bench.material_override = bench_mat
	bench.position = Vector3(0, 0.035, 0)
	world.add_child(bench)

	_add_road(Vector3(PLAYER_FORGE_POS.x, 0, PLAYER_FORGE_POS.z), Vector3(-PIT_RADIUS, 0, 0), 3.0)
	_add_road(Vector3(ENEMY_FORGE_POS.x, 0, ENEMY_FORGE_POS.z), Vector3(PIT_RADIUS, 0, 0), 3.0)
	for spot in ROCK_SPOTS:
		_add_rock(spot)
	_add_map_walls()

func _add_map_walls() -> void:
	# Low basalt kerbs mark the playable square without caging the view.
	var half := MAP_SIZE * 0.5
	for i in range(4):
		var wall := MeshInstance3D.new()
		wall.name = "MapWall"
		var mesh := BoxMesh.new()
		var along_x := i < 2
		mesh.size = Vector3(MAP_SIZE + 2.0, 1.2, 1.2) if along_x else Vector3(1.2, 1.2, MAP_SIZE + 2.0)
		wall.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = COLOR_BASALT
		mat.roughness = 1.0
		wall.material_override = mat
		var sign_z := -1.0 if i % 2 == 0 else 1.0
		wall.position = Vector3(0, 0.6, half * sign_z) if along_x else Vector3(half * sign_z, 0.6, 0)
		world.add_child(wall)

func _add_road(from: Vector3, to: Vector3, width: float) -> void:
	var road := MeshInstance3D.new()
	road.name = "HaulRoad"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.05, from.distance_to(to))
	road.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#B5A488")
	mat.roughness = 1.0
	road.material_override = mat
	road.position = (from + to) * 0.5
	road.position.y = 0.025
	road.rotation.y = atan2(to.x - from.x, to.z - from.z)
	world.add_child(road)

func _add_rock(pos: Vector3) -> void:
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 1.1
	mesh.height = 1.4
	mesh.radial_segments = 5
	rock.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_BASALT
	mat.roughness = 1.0
	rock.material_override = mat
	rock.position = pos + Vector3(0, 0.7, 0)
	rock.rotation.y = pos.x * 0.37
	world.add_child(rock)

func _create_forge(p_team: int, pos: Vector3, node_name: String):
	var forge = ForgeScript.new(p_team)
	forge.name = node_name
	forge.position = pos
	world.add_child(forge)
	# Registered in the structure list so drills inside its radius get network.
	build_manager.structures.append(forge)
	return forge

func _create_vein(pos: Vector3, reserve: int):
	var vein = OreVeinScript.new()
	vein.reserve = reserve
	vein.extraction_rate = 10.0
	vein.position = pos
	world.add_child(vein)
	vein.depleted.connect(_on_vein_depleted)

	var deposit := MeshInstance3D.new()
	deposit.name = "Deposit"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.4
	mesh.bottom_radius = 3.8
	mesh.height = 0.6
	mesh.radial_segments = 6
	deposit.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_HELIX
	mat.roughness = 1.0
	deposit.material_override = mat
	deposit.position = Vector3(0, 0.3, 0)
	vein.add_child(deposit)
	return vein

func _build_starting_economy() -> void:
	var player_veins: Array = []
	var enemy_veins: Array = []
	for z in VEIN_Z:
		player_veins.append(_create_vein(Vector3(PLAYER_VEIN_X, 0, z), 1200))
		enemy_veins.append(_create_vein(Vector3(ENEMY_VEIN_X, 0, z), 1200))

	# One starting drill per side on the first vein, plus a relay for network.
	# Starting infrastructure is free: these are part of the map, not purchases.
	build_manager.place_structure(StructureScript.Type.DRILL, Vector3(PLAYER_VEIN_X, 0, VEIN_Z[0]), player_veins[0], 0, true)
	build_manager.place_structure(StructureScript.Type.DRILL, Vector3(ENEMY_VEIN_X, 0, VEIN_Z[0]), enemy_veins[0], 1, true)
	build_manager.place_structure(StructureScript.Type.RELAY, Vector3(PLAYER_VEIN_X + 6, 0, VEIN_Z[1]), null, 0, true)
	build_manager.place_structure(StructureScript.Type.RELAY, Vector3(ENEMY_VEIN_X - 6, 0, VEIN_Z[1]), null, 1, true)

func _spawn_unit(unit_type: String, p_team: int, pos: Vector3, unit_name: String):
	var scene = UNIT_SCENES[unit_type]
	var unit = scene.instantiate()
	unit.name = unit_name
	unit.team = p_team
	world.add_child(unit)
	unit.global_position = pos
	return unit

func _spawn_starting_units() -> void:
	_spawn_unit("explorer", 0, Vector3(-36, 0, 10), "PlayerExplorer")
	_spawn_unit("tank", 0, Vector3(-33, 0, 10), "PlayerTank")
	_spawn_unit("artillery", 0, Vector3(-36, 0, 14), "PlayerArtillery")
	_spawn_unit("constructor", 0, Vector3(-33, 0, 14), "PlayerConstructor")

	_spawn_unit("tank", 1, Vector3(36, 0, -10), "EnemyTank")
	_spawn_unit("explorer", 1, Vector3(33, 0, -10), "EnemyExplorer")

# --- camera / selection ---------------------------------------------------

func _setup_camera() -> void:
	var node := get_node_or_null("Camera")
	if node is Camera3D:
		camera = node
		camera.map_limit = MAP_SIZE * 0.5 - 4.0
		camera.height = 68.0
		camera.set_focus(Vector3(-10, 0, 4))

func _setup_enemy_ai() -> void:
	var spawn_node := Node3D.new()
	spawn_node.name = "EnemySpawn"
	spawn_node.position = ENEMY_FORGE_POS + Vector3(10, 0, 14)
	world.add_child(spawn_node)

	enemy_ai = EnemyAIScript.new()
	enemy_ai.name = "EnemyAI"
	enemy_ai.wave_interval = 90.0
	enemy_ai.units_per_wave = 3
	enemy_ai.spawn_point = spawn_node
	enemy_ai.spawn_parent = world
	enemy_ai.target_forge = player_forge
	add_child(enemy_ai)

func _setup_selection() -> void:
	selection = SelectionScript.new()
	selection.name = "Selection"
	selection.camera = camera
	add_child(selection)

# --- building placement ---------------------------------------------------

func _on_build_pressed(p_type: int) -> void:
	if _game_over:
		return
	if _placing_type == p_type:
		_cancel_placement()
		return
	_start_placement(p_type)

func _start_placement(p_type: int) -> void:
	_placing_type = p_type
	if selection != null:
		selection.input_enabled = false
	_build_ghost(p_type)
	_update_ghost(get_viewport().get_mouse_position())
	_show_hint(_placement_instruction(), 0.0)
	_refresh_hud()

func _placement_instruction() -> String:
	if _placing_type < 0:
		return ""
	return "%s: clic izquierdo para construir, clic derecho o Esc para cancelar" % BUILD_LABELS[_placing_type]

func _cancel_placement() -> void:
	_placing_type = -1
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_ghost_material = null
	if selection != null:
		selection.input_enabled = true
	_hint_timer = 0.0
	if _hud_hint != null:
		_hud_hint.text = ""
	if _hint_panel != null:
		_hint_panel.visible = false
	_refresh_hud()

func _build_ghost(p_type: int) -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = MeshInstance3D.new()
	_ghost.name = "PlacementGhost"
	var mesh := CylinderMesh.new()
	var dims := _structure_dimensions(p_type)
	mesh.top_radius = dims.x * 0.8
	mesh.bottom_radius = dims.x
	mesh.height = dims.y
	mesh.radial_segments = 8
	_ghost.mesh = mesh
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.albedo_color = Color(COLOR_HELIX, 0.45)
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost.material_override = _ghost_material
	_ghost.position.y = dims.y * 0.5
	world.add_child(_ghost)

func _structure_dimensions(p_type: int) -> Vector2:
	match p_type:
		StructureScript.Type.DRILL:
			return Vector2(1.2, 2.2)
		StructureScript.Type.RELAY:
			return Vector2(0.5, 3.6)
		StructureScript.Type.REFINERY:
			return Vector2(2.0, 2.8)
		StructureScript.Type.SOLAR:
			return Vector2(2.4, 0.6)
	return Vector2(1.4, 1.6)

func _update_ghost(screen_pos: Vector2) -> void:
	if _placing_type < 0 or _ghost == null or not is_instance_valid(_ghost):
		return
	if camera == null or not camera.has_method("ground_point"):
		return
	var point = camera.ground_point(screen_pos)
	if point == null:
		_ghost.visible = false
		return
	var check: Dictionary = build_manager.validate_placement(_placing_type, point)
	_ghost.visible = true
	_ghost_valid = check["ok"]
	var resolved: Vector3 = check.get("position", point)
	_ghost.position = Vector3(resolved.x, _structure_dimensions(_placing_type).y * 0.5, resolved.z)
	if _ghost_material != null:
		_ghost_material.albedo_color = Color(COLOR_HELIX, 0.45) if _ghost_valid else Color(COLOR_DANGER, 0.45)

func _try_place() -> void:
	if _placing_type < 0:
		return
	var point = camera.ground_point(get_viewport().get_mouse_position()) if camera != null else null
	if point == null:
		return
	var check: Dictionary = build_manager.place_structure_checked(_placing_type, point, 0)
	if check["ok"]:
		_show_hint("%s construido en %s" % [BUILD_LABELS[_placing_type], str(check["position"])], 2.0)
		_refresh_hud()
		_update_ghost(get_viewport().get_mouse_position())
	else:
		_show_hint(str(check["reason"]), 3.0)

func _unhandled_input(event: InputEvent) -> void:
	if _game_over or _placing_type < 0:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_try_place()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_placement()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_placement()
		get_viewport().set_input_as_handled()

# --- HUD -----------------------------------------------------------------

func _make_hud_label(parent: Node, pos: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label

func _make_panel(parent: Node, node_name: String) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = Color(COLOR_HELIX, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.layer = 10
	add_child(hud)

	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)

	var status := _make_panel(root, "StatusPanel")
	status.position = Vector2(16, 16)
	status.size = Vector2(360, 104)

	_hud_ore = _make_hud_label(root, Vector2(30, 26), 20, COLOR_HELIX)
	_hud_energy = _make_hud_label(root, Vector2(30, 58), 20, COLOR_CERAMIC)

	_hud_alert = _make_hud_label(root, Vector2(16, 128), 15, COLOR_DANGER)

	var wave := _make_panel(root, "WavePanel")
	wave.anchor_left = 1.0
	wave.anchor_right = 1.0
	wave.offset_left = -336.0
	wave.offset_right = -16.0
	wave.offset_top = 16.0
	wave.offset_bottom = 84.0

	_hud_wave = _make_hud_label(root, Vector2(0, 0), 16, COLOR_CERAMIC)
	_hud_wave.anchor_left = 1.0
	_hud_wave.anchor_right = 1.0
	_hud_wave.offset_left = -320.0
	_hud_wave.offset_right = -30.0
	_hud_wave.offset_top = 30.0
	_hud_wave.offset_bottom = 60.0
	_hud_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var selection_panel := _make_panel(root, "SelectionPanel")
	selection_panel.anchor_top = 1.0
	selection_panel.anchor_bottom = 1.0
	selection_panel.offset_left = 16.0
	selection_panel.offset_right = 496.0
	selection_panel.offset_top = -122.0
	selection_panel.offset_bottom = -86.0

	_hud_selection = _make_hud_label(root, Vector2(0, 0), 15, COLOR_LIMESTONE)
	_hud_selection.anchor_top = 1.0
	_hud_selection.anchor_bottom = 1.0
	_hud_selection.offset_left = 28.0
	_hud_selection.offset_right = 486.0
	_hud_selection.offset_top = -115.0
	_hud_selection.offset_bottom = -90.0

	_hint_panel = _make_panel(root, "HintPanel")
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 16.0
	_hint_panel.offset_right = 640.0
	_hint_panel.offset_top = -158.0
	_hint_panel.offset_bottom = -126.0
	_hint_panel.visible = false

	_hud_hint = _make_hud_label(root, Vector2(0, 0), 14, COLOR_HELIX)
	_hud_hint.anchor_top = 1.0
	_hud_hint.anchor_bottom = 1.0
	_hud_hint.offset_left = 28.0
	_hud_hint.offset_right = 630.0
	_hud_hint.offset_top = -153.0
	_hud_hint.offset_bottom = -130.0

	var build_bar := _make_panel(root, "BuildBar")
	build_bar.anchor_left = 0.0
	build_bar.anchor_right = 1.0
	build_bar.anchor_top = 1.0
	build_bar.anchor_bottom = 1.0
	build_bar.offset_left = 0.0
	build_bar.offset_right = 0.0
	build_bar.offset_top = -76.0
	build_bar.offset_bottom = 0.0

	var index := 0
	for p_type in BUILD_ORDER:
		var button := _make_build_button(root, p_type)
		button.position = Vector2(16 + index * 150, 0)
		button.anchor_top = 1.0
		button.anchor_bottom = 1.0
		button.offset_left = 16 + index * 150
		button.offset_right = 156 + index * 150
		button.offset_top = -62.0
		button.offset_bottom = -14.0
		_build_buttons[p_type] = button
		index += 1

	_refresh_hud()

func _make_build_button(parent: Node, p_type: int) -> Button:
	var data: Dictionary = StructureScript.DATA.get(p_type, {})
	var button := Button.new()
	button.name = "Build%s" % String(BUILD_LABELS[p_type])
	button.text = "%s  %d" % [BUILD_LABELS[p_type], int(data.get("ore_cost", 0))]
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", COLOR_CERAMIC)
	button.add_theme_color_override("font_hover_color", COLOR_HELIX)
	button.add_theme_color_override("font_pressed_color", COLOR_BASALT)

	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_BASALT
	normal.border_color = Color(COLOR_HELIX, 0.55)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(2)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	button.add_theme_stylebox_override("normal", normal)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.196, 0.184, 0.157, 1.0)
	hover.border_color = COLOR_HELIX
	button.add_theme_stylebox_override("hover", hover)

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(COLOR_HELIX, 0.85)
	pressed.border_color = COLOR_HELIX
	button.add_theme_stylebox_override("pressed", pressed)

	button.pressed.connect(_on_build_pressed.bind(p_type))
	parent.add_child(button)
	return button

func _compute_rates() -> Dictionary:
	var ore_rate := 0.0
	var energy_rate := 0.0
	for s in build_manager.structures:
		if s == null or not is_instance_valid(s) or s.team != 0:
			continue
		if s.has_method("is_forge") and s.is_forge():
			energy_rate += ForgeScript.ENERGY_PER_SECOND
			continue
		if s.has_method("is_drill") and s.is_drill():
			# A drill only draws power while it is actually extracting.
			if s.linked_vein != null and s.linked_vein.reserve > 0 and economy.energy > 0:
				ore_rate += s.linked_vein.extraction_rate * StructureScript.compute_extraction_multiplier(s, build_manager.structures)
				energy_rate += s.power_draw
			continue
		energy_rate += s.power_draw
	return {"ore": ore_rate, "energy": energy_rate}

func _refresh_hud() -> void:
	if _hud_ore == null:
		return
	var rates := _compute_rates()
	_hud_ore.text = "MENA      %d      (%+.1f/s)" % [economy.ore, rates["ore"]]
	_hud_energy.text = "ENERGIA   %d      (%+.1f/s)" % [economy.energy, rates["energy"]]

	if _hud_wave != null:
		if enemy_ai != null and is_instance_valid(enemy_ai) and enemy_ai.target_forge != null:
			var next_wave: float = enemy_ai.time_to_next_wave()
			_hud_wave.text = "OLEADA %d EN  %d:%02d" % [
				enemy_ai.waves_spawned + 1, int(next_wave) / 60, int(next_wave) % 60]
		else:
			_hud_wave.text = ""

	if _hud_alert != null:
		if _alert_timer > 0.0:
			_hud_alert.text = _alert_text
		elif economy.energy <= 0:
			_hud_alert.text = "SIN ENERGIA: LOS POZOS SE DETUVIERON"
		elif economy.ore < 50:
			_hud_alert.text = "MENA BAJA: REVISA LOS POZOS"
		else:
			_hud_alert.text = ""

	var count := 0
	var health := 0
	var max_health := 0
	if selection != null and is_instance_valid(selection):
		for unit in selection.selected_units:
			if is_instance_valid(unit) and unit.current_health > 0:
				count += 1
				health += unit.current_health
				max_health += unit.max_health
	if count == 0:
		_hud_selection.text = "SELECCION  -"
	else:
		_hud_selection.text = "SELECCION  %d UNIDAD(ES)   HP %d/%d" % [count, health, max_health]

	for p_type in _build_buttons.keys():
		var button: Button = _build_buttons[p_type]
		var data: Dictionary = StructureScript.DATA.get(p_type, {})
		var affordable: bool = economy.can_afford(int(data.get("ore_cost", 0)), int(data.get("energy_cost", 0)))
		var active: bool = _placing_type == p_type
		var prefix := "> " if active else ""
		button.text = "%s%s  %d" % [prefix, BUILD_LABELS[p_type], int(data.get("ore_cost", 0))]
		button.modulate = Color(1, 1, 1, 1) if affordable or active else Color(0.62, 0.56, 0.5, 1)

func _show_hint(message: String, seconds: float) -> void:
	if _hud_hint == null:
		return
	_hud_hint.text = message
	_hint_timer = seconds
	if _hint_panel != null:
		_hint_panel.visible = message != ""

func _set_alert(message: String, seconds: float) -> void:
	_alert_text = message
	_alert_timer = seconds
	if _hud_alert != null:
		_hud_alert.text = message

func _on_vein_depleted() -> void:
	_set_alert("VETA AGOTADA", 6.0)

# --- win / lose ----------------------------------------------------------

func _on_forge_died(team: int) -> void:
	if _game_over:
		return
	var winner := 1 - team
	var cause := "Tu Forja fue destruida." if team == 0 else "La Forja enemiga fue destruida."
	game_over(winner, cause)

func game_over(winner: int, cause: String) -> void:
	if _game_over:
		return
	_game_over = true
	_cancel_placement()
	if selection != null:
		selection.enabled = false
	if enemy_ai != null and is_instance_valid(enemy_ai):
		enemy_ai.enabled = false

	var layer := CanvasLayer.new()
	layer.name = "GameOver"
	layer.layer = 100
	add_child(layer)

	var overlay := ColorRect.new()
	overlay.name = "Overlay"
	overlay.color = Color(0.149, 0.141, 0.122, 0.85)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	var result_label := Label.new()
	result_label.name = "ResultLabel"
	result_label.text = ("VICTORIA" if winner == 0 else "DERROTA") + "\n" + cause
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 56)
	result_label.add_theme_color_override("font_color", COLOR_HELIX if winner == 0 else COLOR_DANGER)
	result_label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	result_label.add_theme_constant_override("outline_size", 8)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(result_label)

	get_tree().paused = true
	print("GAME OVER: winner=%d cause=%s" % [winner, cause])
