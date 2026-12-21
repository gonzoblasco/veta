extends Node3D

# VETA E3 playable slice: terrain, two forges, economy, combat units, enemy
# waves, RTS camera, selection and a dynamic HUD. Everything is built from
# primitives in code so the slice has no external assets.
#
# HUD layout keeps the centre clear: resources and alerts top-left, wave clock
# top-right, selection and the build catalogue along the bottom edge.
#
# E7: this scene is the game session, not the boot screen. The shell
# (`scenes/app.tscn`) instantiates it on Start. Esc freezes the tree behind a
# pause layer; the end screen offers retry and main menu. Both are requests the
# shell fulfils, so the world itself never changes scenes.

const StructureScript = preload("res://scripts/structure.gd")
const EconomyScript = preload("res://scripts/economy.gd")
const BuildManagerScript = preload("res://scripts/build_manager.gd")
const ForgeScript = preload("res://scripts/forge.gd")
const OreVeinScript = preload("res://scripts/ore_vein.gd")
const EnemyAIScript = preload("res://scripts/enemy_ai.gd")
const SelectionScript = preload("res://scripts/selection.gd")
const FogScript = preload("res://scripts/fog_of_war.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const NavigationScript = preload("res://scripts/navigation.gd")
const UIKit = preload("res://scripts/ui_kit.gd")
const PauseMenuScript = preload("res://scripts/pause_menu.gd")
const DrillPanelScript = preload("res://scripts/drill_panel.gd")
const SelectionCardScript = preload("res://scripts/selection_card.gd")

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
const PIT_RADIUS := 10.5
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
	Vector3(-9, 0, -41), Vector3(12, 0, 27), Vector3(-44, 0, 12),
	Vector3(-38, 0, -22), Vector3(38, 0, 8), Vector3(44, 0, -14),
	Vector3(-18, 0, -30), Vector3(20, 0, 30), Vector3(-27, 0, 40),
	Vector3(30, 0, -42),
]
# (x, z, radius) for darker ground patches.
const PATCH_SPOTS := [
	Vector3(-14, 26, 8.0), Vector3(16, -22, 9.0), Vector3(-38, -14, 6.5),
	Vector3(35, 17, 7.0), Vector3(6, 42, 8.5), Vector3(-24, 34, 5.5),
]

const COLOR_BASALT := Color("#26241F")
const COLOR_LIMESTONE := Color("#C9B79A")
const COLOR_HELIX := Color("#D9A21B")
const COLOR_RUST := Color("#B04A2A")
const COLOR_CERAMIC := Color("#E9E3D6")
const COLOR_DANGER := Color("#D9432F")
const PANEL_BG := Color(0.149, 0.141, 0.122, 0.92)

const BUILD_LABELS := StructureScript.LABELS
const CONSTRUCTION_DONE_TEXT := "CONSTRUCCIÓN COMPLETA"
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
var fog
var minimap
# E8: panel for a selected own drill (reserve, rate, depletion). Public for tests.
var drill_panel = null
# E9: selection card (unit, group or structure). Public for tests.
var selection_card = null
var navigation
# Autoload from project.godot; null when the manager is missing, so the slice
# still boots and runs silent.
var audio = null

# E7: the world scene is a game session, not the shell. Pause freezes the tree
# and hands input to its own always-processing layer; restart and main menu are
# requests the shell (app.gd) fulfils, so the world never owns scene changes.
signal restart_requested
signal menu_requested

var paused: bool = false
var retry_button: Button = null
var menu_button: Button = null

var _hud_ore: Label
var _hud_ore_rate: Label
var _hud_energy: Label
var _hud_energy_rate: Label
var _hud_alert: Label
var _hud_wave: Label
var _hud_hint: Label
var _hud_audio: Label
var _hint_panel: Panel
var _build_buttons: Dictionary = {}
var _hud_timer: float = 0.0
var _game_over: bool = false
var _hud_layer: CanvasLayer = null
var _pause_menu = null

var _placing_type: int = -1
var _ghost: MeshInstance3D = null
var _ghost_material: StandardMaterial3D = null
var _ghost_valid: bool = false
var _hint_timer: float = 0.0
var _alert_text: String = ""
var _alert_timer: float = 0.0
var _drill_audio_timer: float = 0.0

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
	_setup_navigation()

	player_forge = _create_forge(0, PLAYER_FORGE_POS, "PlayerForge")
	enemy_forge = _create_forge(1, ENEMY_FORGE_POS, "EnemyForge")
	player_forge.died.connect(_on_forge_died)
	enemy_forge.died.connect(_on_forge_died)

	_build_starting_economy()
	_spawn_starting_units()
	_setup_camera()
	_setup_enemy_ai()
	_setup_selection()
	_setup_fog()
	_build_hud()
	_setup_audio()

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
	_drill_audio_timer -= delta
	if _drill_audio_timer <= 0.0:
		_drill_audio_timer = 0.5
		_sync_drill_audio()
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
	rim_mat.albedo_color = COLOR_BASALT
	rim_mat.roughness = 1.0
	rim.material_override = rim_mat
	rim.position = Vector3(0, 0.1, 0)
	world.add_child(rim)

	# Inner bench: a darker disc inside the pit reads as depth without carving
	# the ground mesh.
	var bench := MeshInstance3D.new()
	bench.name = "PitBench"
	var bench_mesh := CylinderMesh.new()
	bench_mesh.top_radius = 6.4
	bench_mesh.bottom_radius = 6.4
	bench_mesh.height = 0.02
	bench_mesh.radial_segments = 24
	bench.mesh = bench_mesh
	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color("#1B1A17")
	bench_mat.roughness = 1.0
	bench.material_override = bench_mat
	bench.position = Vector3(0, 0.035, 0)
	world.add_child(bench)

	var inner := MeshInstance3D.new()
	inner.name = "PitInner"
	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 3.4
	inner_mesh.bottom_radius = 3.4
	inner_mesh.height = 0.02
	inner_mesh.radial_segments = 24
	inner.mesh = inner_mesh
	inner.material_override = _flat_material(Color("#12110F"))
	inner.position = Vector3(0, 0.05, 0)
	world.add_child(inner)

	# Terrace rings around the pit, then patches and haul roads: all cosmetic,
	# no collision, just breaking the flat tan plane.
	_add_flat_ring(12.2, 13.6, 0.012, Color("#C4B49A"))
	_add_flat_ring(15.2, 16.6, 0.016, Color("#C0B096"))
	_add_flat_ring(18.2, 19.6, 0.02, Color("#BCAC92"))
	for patch in PATCH_SPOTS:
		_add_patch(Vector3(patch.x, 0, patch.y), patch.z, Color("#B7A68C"))

	_add_road(Vector3(PLAYER_FORGE_POS.x, 0, PLAYER_FORGE_POS.z), Vector3(-PIT_RADIUS, 0, 0), 4.0)
	_add_road(Vector3(ENEMY_FORGE_POS.x, 0, ENEMY_FORGE_POS.z), Vector3(PIT_RADIUS, 0, 0), 4.0)
	_add_road(Vector3(PLAYER_VEIN_X, 0, VEIN_Z[2]), Vector3(-12, 0, 12), 2.6)
	_add_road(Vector3(ENEMY_VEIN_X, 0, VEIN_Z[0]), Vector3(12, 0, -12), 2.6)
	for spot in ROCK_SPOTS:
		_add_rock(spot)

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

func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.metallic = 0.0
	return mat

func _add_flat_ring(inner: float, outer: float, y: float, color: Color) -> void:
	var mesh := ImmediateMesh.new()
	var mat := _flat_material(color)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	var segments := 64
	for i in range(segments + 1):
		var angle := TAU * float(i) / float(segments)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		mesh.surface_add_vertex(dir * inner + Vector3(0, y, 0))
		mesh.surface_add_vertex(dir * outer + Vector3(0, y, 0))
	mesh.surface_end()
	var ring := MeshInstance3D.new()
	ring.name = "Terrace"
	ring.mesh = mesh
	world.add_child(ring)

func _add_patch(pos: Vector3, radius: float, color: Color) -> void:
	var patch := MeshInstance3D.new()
	patch.name = "Patch"
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.05
	mesh.height = 0.02
	mesh.radial_segments = 24
	patch.mesh = mesh
	patch.material_override = _flat_material(color)
	patch.position = pos + Vector3(0, 0.008, 0)
	world.add_child(patch)

func _add_rock(pos: Vector3) -> void:
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	var scale := 0.7 + fmod(absf(pos.x * 0.13 + pos.z * 0.07), 1.0) * 0.9
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5 * scale
	mesh.bottom_radius = 1.1 * scale
	mesh.height = 1.4 * scale
	mesh.radial_segments = 5
	rock.mesh = mesh
	rock.material_override = _flat_material(COLOR_BASALT)
	rock.position = pos + Vector3(0, 0.7 * scale, 0)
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

	# Dark ore body with amber survey grid: reads as a marked deposit instead
	# of a yellow blob, and keeps the amber signal at distance.
	var base := MeshInstance3D.new()
	base.name = "VeinBase"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 4.1
	base_mesh.bottom_radius = 4.4
	base_mesh.height = 0.2
	base_mesh.radial_segments = 6
	base.mesh = base_mesh
	base.material_override = _flat_material(COLOR_BASALT)
	base.position = Vector3(0, 0.1, 0)
	vein.add_child(base)

	var deposit := MeshInstance3D.new()
	deposit.name = "Deposit"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.2
	mesh.bottom_radius = 3.6
	mesh.height = 0.5
	mesh.radial_segments = 6
	deposit.mesh = mesh
	deposit.material_override = _flat_material(Color("#3B342A"))
	deposit.position = Vector3(0, 0.45, 0)
	vein.add_child(deposit)

	var rim := MeshInstance3D.new()
	rim.name = "VeinRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 3.15
	rim_mesh.outer_radius = 3.4
	rim_mesh.rings = 6
	rim_mesh.ring_segments = 6
	rim.mesh = rim_mesh
	rim.material_override = _flat_material(COLOR_HELIX)
	rim.position = Vector3(0, 0.62, 0)
	vein.add_child(rim)

	for offset in [-1.25, 1.25]:
		var line_x := MeshInstance3D.new()
		line_x.name = "GridLine"
		var bx := BoxMesh.new()
		bx.size = Vector3(6.0, 0.05, 0.14)
		line_x.mesh = bx
		line_x.material_override = _flat_material(COLOR_HELIX)
		line_x.position = Vector3(0, 0.66, offset)
		vein.add_child(line_x)

		var line_z := MeshInstance3D.new()
		line_z.name = "GridLine"
		var bz := BoxMesh.new()
		bz.size = Vector3(0.14, 0.05, 6.0)
		line_z.mesh = bz
		line_z.material_override = _flat_material(COLOR_HELIX)
		line_z.position = Vector3(offset, 0.66, 0)
		vein.add_child(line_z)
	return vein

func _build_starting_economy() -> void:
	var player_veins: Array = []
	var enemy_veins: Array = []
	for z in VEIN_Z:
		player_veins.append(_create_vein(Vector3(PLAYER_VEIN_X, 0, z), 1200))
		enemy_veins.append(_create_vein(Vector3(ENEMY_VEIN_X, 0, z), 1200))

	# One starting drill per side on the first vein, plus a relay for network.
	# Starting infrastructure is free: these are part of the map, not purchases.
	build_manager.place_structure(StructureScript.Type.DRILL, Vector3(PLAYER_VEIN_X, 0, VEIN_Z[1]), player_veins[1], 0, true)
	build_manager.place_structure(StructureScript.Type.DRILL, Vector3(ENEMY_VEIN_X, 0, VEIN_Z[1]), enemy_veins[1], 1, true)
	build_manager.place_structure(StructureScript.Type.RELAY, Vector3(-46, 0, 10), null, 0, true)
	build_manager.place_structure(StructureScript.Type.RELAY, Vector3(46, 0, -10), null, 1, true)

func _spawn_unit(unit_type: String, p_team: int, pos: Vector3, unit_name: String):
	var scene = UNIT_SCENES[unit_type]
	var unit = scene.instantiate()
	unit.name = unit_name
	unit.team = p_team
	world.add_child(unit)
	unit.global_position = pos
	return unit

func _spawn_starting_units() -> void:
	_spawn_unit("explorer", 0, Vector3(-34, 0, 7), "PlayerExplorer")
	_spawn_unit("tank", 0, Vector3(-29, 0, 7), "PlayerTank")
	_spawn_unit("artillery", 0, Vector3(-34, 0, 13), "PlayerArtillery")
	_spawn_unit("constructor", 0, Vector3(-28, 0, 13.5), "PlayerConstructor")

	_spawn_unit("tank", 1, Vector3(36, 0, -10), "EnemyTank")
	_spawn_unit("explorer", 1, Vector3(33, 0, -10), "EnemyExplorer")

# --- navigation -----------------------------------------------------------

# Baked at runtime from script geometry: the pit is a hole and the map edge is
# the boundary. Units spawned after this pick the region up from the world map.
func _setup_navigation() -> void:
	navigation = NavigationScript.new()
	navigation.name = "Navigation"
	world.add_child(navigation)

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

func _setup_fog() -> void:
	fog = FogScript.new()
	fog.name = "FogOfWar"
	fog.own_team = 0
	world.add_child(fog)
	fog.force_update()

# --- building placement ---------------------------------------------------

func _on_build_pressed(p_type: int) -> void:
	if _game_over:
		return
	if audio != null:
		audio.play_sfx("hud_click")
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
	if event is InputEventMouseButton and event.pressed and not _game_over and _placing_type >= 0:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_try_place()
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_placement()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _game_over:
			return
		if _placing_type >= 0:
			# While placing, Esc cancels the placement; the second Esc pauses.
			_cancel_placement()
		else:
			toggle_pause()
		get_viewport().set_input_as_handled()

# --- pause ---------------------------------------------------------------

func is_hud_visible() -> bool:
	return _hud_layer != null and _hud_layer.visible

func toggle_pause() -> void:
	if _game_over:
		return
	if paused:
		resume_game()
	else:
		pause_game()

func pause_game() -> void:
	if paused or _game_over:
		return
	paused = true
	if _placing_type >= 0:
		_cancel_placement()
	if selection != null:
		selection.input_enabled = false
	# No gameplay HUD behind a menu, only the frozen battlefield.
	if _hud_layer != null:
		_hud_layer.visible = false
	if audio != null:
		# Music ducks, every one-shot and the drill loop stop.
		audio.set_game_paused(true)

	_pause_menu = PauseMenuScript.new()
	_pause_menu.name = "PauseMenu"
	_pause_menu.resume_requested.connect(resume_game)
	_pause_menu.restart_requested.connect(_request_restart)
	_pause_menu.menu_requested.connect(_request_menu)
	add_child(_pause_menu)
	get_tree().paused = true
	print("PAUSE: tree paused, world frozen")

func resume_game() -> void:
	if not paused:
		return
	paused = false
	get_tree().paused = false
	if _pause_menu != null and is_instance_valid(_pause_menu):
		# Detach now: queue_free alone would leave the layer findable for the
		# rest of the frame, and the pause menu is gone the moment Esc lands.
		remove_child(_pause_menu)
		_pause_menu.queue_free()
	_pause_menu = null
	if _hud_layer != null:
		_hud_layer.visible = true
	if selection != null:
		selection.input_enabled = true
	if audio != null:
		audio.set_game_paused(false)

func _request_restart() -> void:
	_leave_menu_state()
	restart_requested.emit()

func _request_menu() -> void:
	_leave_menu_state()
	menu_requested.emit()

func _leave_menu_state() -> void:
	get_tree().paused = false
	paused = false
	if _pause_menu != null and is_instance_valid(_pause_menu):
		# Detach now: queue_free alone would leave the layer findable for the
		# rest of the frame, and the pause menu is gone the moment Esc lands.
		remove_child(_pause_menu)
		_pause_menu.queue_free()
	_pause_menu = null

# --- audio ---------------------------------------------------------------

# Audio is wired to real game signals, not polled state: structure_built for
# the build hit, unit.fired and unit.died for combat, wave_spawned for the
# alarm, and game_over for the end sting. The drill loop follows the actual
# drill state (a drill on a live vein) so it stops on depletion or game over.
func _setup_audio() -> void:
	audio = get_node_or_null("/root/AudioManager")
	if audio == null:
		return
	audio.clear_duck()
	audio.play_music()
	build_manager.structure_completed.connect(_on_structure_completed)
	if selection != null and is_instance_valid(selection):
		selection.selection_changed.connect(_on_selection_changed)
	if enemy_ai != null and is_instance_valid(enemy_ai) and enemy_ai.has_signal("wave_spawned"):
		enemy_ai.wave_spawned.connect(_on_wave_spawned)
	get_tree().node_added.connect(_on_node_added)
	for child in world.get_children():
		_hook_unit(child)

func _on_node_added(node: Node) -> void:
	# Groups are populated in the child's _ready, after node_added fires, so the
	# hook is deferred and re-checks membership.
	if node is Node3D:
		_hook_unit.call_deferred(node)

func _hook_unit(node) -> void:
	if audio == null or node == null or not is_instance_valid(node):
		return
	if not (node is Node3D) or not node.is_in_group("unit"):
		return
	if not _in_own_world(node) or node.has_meta("veta_audio_hook"):
		return
	node.set_meta("veta_audio_hook", true)
	if node.has_signal("fired"):
		node.fired.connect(_on_unit_fired)
	if node.has_signal("died"):
		node.died.connect(_on_unit_died_audio)

func _in_own_world(node: Node) -> bool:
	var current: Node = node.get_parent()
	while current != null:
		if current == world:
			return true
		current = current.get_parent()
	return false

func _on_unit_fired(unit) -> void:
	if audio == null or unit == null or not is_instance_valid(unit):
		return
	match unit.unit_type:
		"tank":
			audio.play_sfx("tank_shot")
		"artillery":
			audio.play_sfx("artillery_shot")

func _on_unit_died_audio(_unit) -> void:
	if audio == null:
		return
	audio.play_sfx("unit_death")

# E9: the completion hit and the alert fire when a structure becomes operational,
# not when it is placed. A structure born built (start map, tests) announces
# itself too, through the same signal.
func _on_structure_completed(structure, p_team: int) -> void:
	if p_team != 0:
		return
	if audio != null:
		audio.play_sfx("build_complete")
	if structure != null and is_instance_valid(structure) and structure.get("build_time") != null and structure.build_time > 0.0 and structure.build_progress >= structure.build_time and not _game_over:
		_set_alert(CONSTRUCTION_DONE_TEXT, 3.0, false)
	_sync_drill_audio()

func _on_selection_changed() -> void:
	if audio != null:
		audio.play_sfx("hud_click")

func _on_wave_spawned(wave_index: int) -> void:
	if audio != null:
		audio.play_sfx("wave_alarm")
	_set_alert("OLEADA ENEMIGA %d" % wave_index, 4.0)

func _sync_drill_audio() -> void:
	if audio == null:
		return
	var active := false
	for s in build_manager.structures:
		if s == null or not is_instance_valid(s) or s.team != 0:
			continue
		if not s.has_method("is_drill") or not s.is_drill() or s.under_construction:
			continue
		if s.linked_vein != null and is_instance_valid(s.linked_vein) and s.linked_vein.reserve > 0:
			active = true
			break
	if active:
		audio.play_loop("drill_loop")
	else:
		audio.stop_loop()

func _exit_tree() -> void:
	if audio != null and is_instance_valid(audio):
		audio.stop_loop()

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
	_hud_layer = hud

	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)

	# Status: caption / big value / net rate, two rows. Separate labels keep the
	# columns aligned with the default proportional font.
	var status := _make_panel(root, "StatusPanel")
	status.position = Vector2(16, 16)
	status.size = Vector2(396, 132)

	_make_hud_label(root, Vector2(30, 22), 13, COLOR_LIMESTONE).text = "MENA"
	_hud_ore = _make_hud_label(root, Vector2(30, 38), 26, COLOR_HELIX)
	_hud_ore.size = Vector2(170, 34)
	_hud_ore_rate = _make_hud_label(root, Vector2(206, 47), 15, COLOR_LIMESTONE)
	_hud_ore_rate.size = Vector2(164, 20)
	_hud_ore_rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_make_hud_label(root, Vector2(30, 80), 13, COLOR_LIMESTONE).text = "ENERGIA"
	_hud_energy = _make_hud_label(root, Vector2(30, 96), 26, COLOR_CERAMIC)
	_hud_energy.size = Vector2(170, 34)
	_hud_energy_rate = _make_hud_label(root, Vector2(206, 105), 15, COLOR_LIMESTONE)
	_hud_energy_rate.size = Vector2(164, 20)
	_hud_energy_rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_hud_alert = _make_hud_label(root, Vector2(16, 156), 15, COLOR_DANGER)
	_hud_audio = _make_hud_label(root, Vector2(16, 184), 13, COLOR_LIMESTONE)

	var wave := _make_panel(root, "WavePanel")
	wave.anchor_left = 1.0
	wave.anchor_right = 1.0
	wave.offset_left = -340.0
	wave.offset_right = -16.0
	wave.offset_top = 16.0
	wave.offset_bottom = 76.0

	_hud_wave = _make_hud_label(root, Vector2(0, 0), 16, COLOR_CERAMIC)
	_hud_wave.anchor_left = 1.0
	_hud_wave.anchor_right = 1.0
	_hud_wave.offset_left = -324.0
	_hud_wave.offset_right = -30.0
	_hud_wave.offset_top = 30.0
	_hud_wave.offset_bottom = 56.0
	_hud_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# E9: the selection card replaces the old one-line text. Same bottom-left
	# slot, just above the build bar; the hint line sits above it.
	selection_card = SelectionCardScript.new()
	selection_card.name = "SelectionCard"
	selection_card.anchor_top = 1.0
	selection_card.anchor_bottom = 1.0
	selection_card.offset_left = 16.0
	selection_card.offset_top = -94.0 - SelectionCardScript.PANEL_SIZE.y
	selection_card.offset_right = 16.0 + SelectionCardScript.PANEL_SIZE.x
	selection_card.offset_bottom = -94.0
	selection_card.bind(selection, build_manager, economy)
	root.add_child(selection_card)

	_hint_panel = _make_panel(root, "HintPanel")
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 16.0
	_hint_panel.offset_right = 676.0
	_hint_panel.offset_top = -214.0
	_hint_panel.offset_bottom = -182.0
	_hint_panel.visible = false

	_hud_hint = _make_hud_label(root, Vector2(0, 0), 14, COLOR_HELIX)
	_hud_hint.anchor_top = 1.0
	_hud_hint.anchor_bottom = 1.0
	_hud_hint.offset_left = 30.0
	_hud_hint.offset_right = 666.0
	_hud_hint.offset_top = -209.0
	_hud_hint.offset_bottom = -186.0

	var build_bar := _make_panel(root, "BuildBar")
	build_bar.anchor_left = 0.0
	build_bar.anchor_right = 1.0
	build_bar.anchor_top = 1.0
	build_bar.anchor_bottom = 1.0
	build_bar.offset_left = 0.0
	build_bar.offset_right = 0.0
	build_bar.offset_top = -84.0
	build_bar.offset_bottom = 0.0

	var index := 0
	for p_type in BUILD_ORDER:
		var button := _make_build_button(root, p_type)
		button.anchor_top = 1.0
		button.anchor_bottom = 1.0
		button.offset_left = 16 + index * 172
		button.offset_right = 176 + index * 172
		button.offset_top = -68.0
		button.offset_bottom = -14.0
		_build_buttons[p_type] = button
		index += 1

	# Minimap sits above the build bar so the catalogue keeps the full bottom
	# edge and the panel never covers a button.
	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.camera = camera
	minimap.fog = fog
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 1.0
	minimap.anchor_bottom = 1.0
	minimap.offset_left = -16.0 - float(MinimapScript.SIZE)
	minimap.offset_right = -16.0
	minimap.offset_top = -94.0 - float(MinimapScript.SIZE)
	minimap.offset_bottom = -94.0
	root.add_child(minimap)

	# Drill panel sits under the status block, top left. It lives on this HUD
	# layer, so pause and the menus hide it with the rest of the HUD.
	drill_panel = DrillPanelScript.new()
	drill_panel.name = "DrillPanel"
	drill_panel.position = Vector2(16, 212)
	drill_panel.bind(build_manager, economy)
	root.add_child(drill_panel)
	if selection != null:
		selection.selection_changed.connect(_sync_drill_panel)

	_refresh_hud()

func _make_build_button(parent: Node, p_type: int) -> Button:
	var data: Dictionary = StructureScript.DATA.get(p_type, {})
	var button := Button.new()
	button.name = "Build%s" % String(BUILD_LABELS[p_type])
	button.text = "%s  %d" % [BUILD_LABELS[p_type], int(data.get("ore_cost", 0))]
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 15)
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
			# Same rate the economy tick applies (and the drill panel shows). A
			# drill only draws power while it is actually extracting.
			var rate: float = s.net_extraction_rate(economy, build_manager.structures)
			ore_rate += rate
			if rate > 0.0:
				energy_rate += s.power_draw
			continue
		if s.get("under_construction") == true:
			continue
		energy_rate += s.power_draw
	return {"ore": ore_rate, "energy": energy_rate}

func _refresh_hud() -> void:
	if _hud_ore == null:
		return
	var rates := _compute_rates()
	_hud_ore.text = "%d" % economy.ore
	_hud_ore_rate.text = "%+.1f/s" % rates["ore"]
	_hud_ore_rate.add_theme_color_override("font_color", COLOR_LIMESTONE if rates["ore"] >= 0.0 else COLOR_DANGER)
	_hud_energy.text = "%d" % economy.energy
	_hud_energy_rate.text = "%+.1f/s" % rates["energy"]
	_hud_energy_rate.add_theme_color_override("font_color", COLOR_LIMESTONE if rates["energy"] >= 0.0 else COLOR_DANGER)

	if _hud_wave != null:
		if enemy_ai != null and is_instance_valid(enemy_ai) and enemy_ai.target_forge != null:
			var next_wave: float = enemy_ai.time_to_next_wave()
			_hud_wave.text = "OLEADA %d  ·  %d:%02d" % [
				enemy_ai.waves_spawned + 1, int(next_wave) / 60, int(next_wave) % 60]
		else:
			_hud_wave.text = ""

	if _hud_alert != null:
		var site_text := construction_alert_text()
		var informative := false
		if _alert_timer > 0.0:
			_hud_alert.text = _alert_text
			informative = _alert_text == CONSTRUCTION_DONE_TEXT
		elif economy.energy <= 0:
			_hud_alert.text = "SIN ENERGIA: LOS POZOS SE DETUVIERON"
		elif site_text != "":
			_hud_alert.text = site_text
			informative = true
		elif economy.ore < 50:
			_hud_alert.text = "MENA BAJA: REVISA LOS POZOS"
		else:
			_hud_alert.text = ""
		# A building site is information, not danger: amber instead of red.
		_hud_alert.add_theme_color_override("font_color", COLOR_HELIX if informative else COLOR_DANGER)

	if _hud_audio != null:
		if audio != null:
			_hud_audio.text = "AUDIO %s  ·  M mute  ·  +/- volumen" % audio.master_label()
		else:
			_hud_audio.text = ""

	if selection_card != null:
		selection_card.refresh_now()
	_sync_drill_panel()

	for p_type in _build_buttons.keys():
		var button: Button = _build_buttons[p_type]
		var data: Dictionary = StructureScript.DATA.get(p_type, {})
		var affordable: bool = economy.can_afford(int(data.get("ore_cost", 0)), int(data.get("energy_cost", 0)))
		var active: bool = _placing_type == p_type
		var prefix := "> " if active else ""
		button.text = "%s%s   %d" % [prefix, BUILD_LABELS[p_type], int(data.get("ore_cost", 0))]
		button.modulate = Color(1, 1, 1, 1) if affordable or active else Color(0.62, 0.56, 0.5, 1)

# "EN OBRA · POZO 62%" for the oldest own site; "+N" when more are running.
func construction_alert_text() -> String:
	var sites: Array = []
	for s in build_manager.structures:
		if s != null and is_instance_valid(s) and s.team == 0 and s.get("under_construction") == true:
			sites.append(s)
	if sites.is_empty():
		return ""
	var first = sites[0]
	var text := "EN OBRA · %s %d%%" % [BUILD_LABELS.get(first.type, "ESTRUCTURA"), int(round(first.build_fraction() * 100.0))]
	if sites.size() > 1:
		text += "  (+%d)" % (sites.size() - 1)
	return text

func _sync_drill_panel() -> void:
	if drill_panel == null:
		return
	var picked = null
	if selection != null and is_instance_valid(selection):
		picked = selection.selected_structure
	drill_panel.show_drill(picked)

func _show_hint(message: String, seconds: float) -> void:
	if _hud_hint == null:
		return
	_hud_hint.text = message
	_hint_timer = seconds
	if _hint_panel != null:
		_hint_panel.visible = message != ""

func _set_alert(message: String, seconds: float, duck: bool = true) -> void:
	_alert_text = message
	_alert_timer = seconds
	if _hud_alert != null:
		_hud_alert.text = message
	# An alert is exactly the moment the ambient bed must step back.
	if duck and audio != null:
		audio.duck_seconds(seconds)

func _on_vein_depleted() -> void:
	_set_alert("VETA AGOTADA", 6.0)
	_sync_drill_audio()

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
	if _hud_layer != null:
		_hud_layer.visible = false
	if audio != null:
		audio.stop_loop()
		audio.play_sfx("victory" if winner == 0 else "defeat")
		audio.set_ducked(true)

	var layer := CanvasLayer.new()
	layer.name = "GameOver"
	layer.layer = 100
	# The tree is paused on this screen, so the buttons must ignore the pause.
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var overlay := ColorRect.new()
	overlay.name = "Overlay"
	overlay.color = Color(0.149, 0.141, 0.122, 0.88)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	var result_label := Label.new()
	result_label.name = "ResultLabel"
	result_label.text = "VICTORIA" if winner == 0 else "DERROTA"
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 64)
	result_label.add_theme_color_override("font_color", COLOR_HELIX if winner == 0 else COLOR_DANGER)
	result_label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	result_label.add_theme_constant_override("outline_size", 10)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_label.offset_top = -120.0
	result_label.offset_bottom = -120.0
	layer.add_child(result_label)

	# The cause is the concrete fact, not a generic "you lost": which Forge
	# fell and therefore what the player has to defend next time.
	var cause_label := Label.new()
	cause_label.name = "CauseLabel"
	cause_label.text = cause
	cause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cause_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cause_label.add_theme_font_size_override("font_size", 22)
	cause_label.add_theme_color_override("font_color", COLOR_CERAMIC)
	cause_label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	cause_label.add_theme_constant_override("outline_size", 6)
	cause_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cause_label.offset_top = -40.0
	cause_label.offset_bottom = -40.0
	layer.add_child(cause_label)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.anchor_left = 0.5
	buttons.anchor_right = 0.5
	buttons.anchor_top = 0.5
	buttons.anchor_bottom = 0.5
	buttons.offset_left = -248.0
	buttons.offset_right = 248.0
	buttons.offset_top = 58.0
	buttons.offset_bottom = 110.0
	buttons.add_theme_constant_override("separation", 16)
	layer.add_child(buttons)

	retry_button = UIKit.button("REINTENTAR", true)
	retry_button.name = "RetryButton"
	retry_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retry_button.pressed.connect(func() -> void:
		UIKit.tick()
		_request_restart())
	buttons.add_child(retry_button)

	menu_button = UIKit.button("MENU PRINCIPAL", false)
	menu_button.name = "MenuButton"
	menu_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_button.pressed.connect(func() -> void:
		UIKit.tick()
		_request_menu())
	buttons.add_child(menu_button)

	get_tree().paused = true
	print("GAME OVER: winner=%d cause=%s" % [winner, cause])
