extends Node3D

# VETA E3 playable slice: terrain, two forges, economy, combat units, enemy
# waves, selection and a dynamic HUD. Everything is built from primitives in
# code so the slice has no external assets.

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
const PIT_RADIUS := 14.0
const PIT_DEPTH := 0.9
const PLAYER_FORGE_POS := Vector3(-42, 0, 0)
const ENEMY_FORGE_POS := Vector3(42, 0, 0)
const PLAYER_VEIN_X := -30.0
const ENEMY_VEIN_X := 30.0
const VEIN_Z := [-24.0, 0.0, 24.0]

var economy
var build_manager
var world: Node3D
var player_forge
var enemy_forge
var enemy_ai
var selection

var _hud_ore: Label
var _hud_energy: Label
var _hud_alert: Label
var _hud_selection: Label
var _hud_timer: float = 0.0
var _game_over: bool = false

func _ready():
    _build_environment()

    world = Node3D.new()
    world.name = "World"
    add_child(world)

    economy = EconomyScript.new()
    economy.name = "Economy"
    add_child(economy)

    build_manager = BuildManagerScript.new()
    build_manager.name = "BuildManager"
    build_manager.economy = economy
    build_manager.world = world
    add_child(build_manager)

    _build_terrain()

    player_forge = _create_forge(0, PLAYER_FORGE_POS, "PlayerForge")
    enemy_forge = _create_forge(1, ENEMY_FORGE_POS, "EnemyForge")
    player_forge.died.connect(_on_forge_died)
    enemy_forge.died.connect(_on_forge_died)

    _build_starting_economy()
    _spawn_starting_units()
    _setup_enemy_ai()
    _setup_selection()
    _build_hud()

    print("VETA E3 slice ready: map %.0fx%.0f, player forge %s, enemy forge %s" % [
        MAP_SIZE, MAP_SIZE, str(PLAYER_FORGE_POS), str(ENEMY_FORGE_POS)])

func _process(delta: float) -> void:
    if _game_over:
        return
    build_manager.tick(delta)
    _hud_timer -= delta
    if _hud_timer <= 0.0:
        _hud_timer = 0.25
        _refresh_hud()

# --- world ---------------------------------------------------------------

func _build_environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#26241F")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#C9B79A")
    env.ambient_light_energy = 0.6
    var world_env := WorldEnvironment.new()
    world_env.name = "WorldEnvironment"
    world_env.environment = env
    add_child(world_env)

func _build_terrain() -> void:
    var ground := MeshInstance3D.new()
    ground.name = "Ground"
    var plane := PlaneMesh.new()
    plane.size = Vector2(MAP_SIZE, MAP_SIZE)
    ground.mesh = plane
    var ground_mat := StandardMaterial3D.new()
    ground_mat.albedo_color = Color("#C9B79A")
    ground_mat.roughness = 1.0
    ground_mat.metallic = 0.0
    ground.material_override = ground_mat
    world.add_child(ground)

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
    pit_mat.albedo_color = Color("#26241F")
    pit_mat.roughness = 1.0
    pit.material_override = pit_mat
    pit.position = Vector3(0, -PIT_DEPTH * 0.5, 0)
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
    rim_mat.albedo_color = Color("#B04A2A")
    rim_mat.roughness = 1.0
    rim.material_override = rim_mat
    rim.position = Vector3(0, 0.1, 0)
    world.add_child(rim)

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

    var deposit := MeshInstance3D.new()
    deposit.name = "Deposit"
    var mesh := CylinderMesh.new()
    mesh.top_radius = 3.4
    mesh.bottom_radius = 3.8
    mesh.height = 0.6
    mesh.radial_segments = 6
    deposit.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#D9A21B")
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
    build_manager.place_structure(StructureScript.Type.DRILL, Vector3(PLAYER_VEIN_X, 0, VEIN_Z[0]), player_veins[0], 0)
    build_manager.place_structure(StructureScript.Type.DRILL, Vector3(ENEMY_VEIN_X, 0, VEIN_Z[0]), enemy_veins[0], 1)
    build_manager.place_structure(StructureScript.Type.RELAY, Vector3(PLAYER_VEIN_X + 6, 0, VEIN_Z[1]), null, 0)
    build_manager.place_structure(StructureScript.Type.RELAY, Vector3(ENEMY_VEIN_X - 6, 0, VEIN_Z[1]), null, 1)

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

func _setup_enemy_ai() -> void:
    var spawn_node := Node3D.new()
    spawn_node.name = "EnemySpawn"
    spawn_node.position = ENEMY_FORGE_POS + Vector3(10, 0, 14)
    world.add_child(spawn_node)

    enemy_ai = EnemyAIScript.new()
    enemy_ai.name = "EnemyAI"
    enemy_ai.wave_interval = 45.0
    enemy_ai.units_per_wave = 3
    enemy_ai.spawn_point = spawn_node
    enemy_ai.spawn_parent = world
    enemy_ai.target_forge = player_forge
    add_child(enemy_ai)

func _setup_selection() -> void:
    selection = SelectionScript.new()
    selection.name = "Selection"
    selection.camera = get_node_or_null("Camera")
    add_child(selection)

# --- HUD -----------------------------------------------------------------

func _make_hud_label(parent: Node, pos: Vector2, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.position = pos
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    label.add_theme_color_override("font_outline_color", Color("#26241F"))
    label.add_theme_constant_override("outline_size", 4)
    parent.add_child(label)
    return label

func _build_hud() -> void:
    var hud := CanvasLayer.new()
    hud.name = "HUD"
    hud.layer = 10
    add_child(hud)

    var panel := ColorRect.new()
    panel.name = "StatusPanel"
    panel.color = Color(0.149, 0.141, 0.122, 0.92)
    panel.position = Vector2(16, 16)
    panel.size = Vector2(340, 116)
    hud.add_child(panel)

    _hud_ore = _make_hud_label(hud, Vector2(30, 26), 20, Color("#D9A21B"))
    _hud_energy = _make_hud_label(hud, Vector2(30, 56), 20, Color("#E9E3D6"))
    _hud_alert = _make_hud_label(hud, Vector2(30, 86), 16, Color("#D9432F"))

    var selection_panel := ColorRect.new()
    selection_panel.name = "SelectionPanel"
    selection_panel.color = Color(0.149, 0.141, 0.122, 0.92)
    selection_panel.position = Vector2(16, 620)
    selection_panel.size = Vector2(420, 40)
    hud.add_child(selection_panel)

    _hud_selection = _make_hud_label(hud, Vector2(30, 630), 16, Color("#C9B79A"))

    _refresh_hud()

func _compute_rates() -> Dictionary:
    var ore_rate := 0.0
    var energy_rate := 0.0
    for s in build_manager.structures:
        if s.get_script() == ForgeScript:
            energy_rate += ForgeScript.ENERGY_PER_SECOND
            continue
        energy_rate += s.power_draw
        if s.is_drill() and s.linked_vein != null and s.linked_vein.reserve > 0:
            ore_rate += s.linked_vein.extraction_rate * StructureScript.compute_extraction_multiplier(s, build_manager.structures)
    return {"ore": ore_rate, "energy": energy_rate}

func _refresh_hud() -> void:
    if _hud_ore == null:
        return
    var rates := _compute_rates()
    _hud_ore.text = "MENA  %d   (%+.1f/s)" % [economy.ore, rates["ore"]]
    _hud_energy.text = "ENERGIA  %d   (%+.1f/s)" % [economy.energy, rates["energy"]]

    if enemy_ai != null and is_instance_valid(enemy_ai) and enemy_ai.target_forge != null:
        var next_wave: float = enemy_ai.time_to_next_wave()
        _hud_alert.text = "Oleada enemiga en %ds" % int(ceil(next_wave))
    else:
        _hud_alert.text = ""

    var count := 0
    var names := PackedStringArray()
    if selection != null and is_instance_valid(selection):
        for unit in selection.selected_units:
            if is_instance_valid(unit):
                count += 1
                names.append(String(unit.name))
    if count == 0:
        _hud_selection.text = "Seleccion: -"
    else:
        _hud_selection.text = "Seleccion: %d unidad(es) - %s" % [count, ", ".join(names)]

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
    result_label.add_theme_color_override("font_color", Color("#D9A21B") if winner == 0 else Color("#D9432F"))
    result_label.add_theme_color_override("font_outline_color", Color("#26241F"))
    result_label.add_theme_constant_override("outline_size", 8)
    result_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(result_label)

    get_tree().paused = true
    print("GAME OVER: winner=%d cause=%s" % [winner, cause])
