extends Node

# Headless test suite for the VETA E3-E8 slice.
# Run: godot --headless --path . --scene res://tests/run_tests.tscn
# Do NOT add --quit-after: it cuts the suite at a few frames, before the async
# cases run, and that run used to exit 0 without reaching the summary.
# Exit code is 0 only when every case passes AND the run reaches "=== SUMMARY".
# If the engine ends the process before that (see _notification), the exit code is 2.

const EconomyScript = preload("res://scripts/economy.gd")
const BuildManagerScript = preload("res://scripts/build_manager.gd")
const StructureScript = preload("res://scripts/structure.gd")
const OreVeinScript = preload("res://scripts/ore_vein.gd")
const ForgeScript = preload("res://scripts/forge.gd")
const EnemyAIScript = preload("res://scripts/enemy_ai.gd")
const CameraScript = preload("res://scripts/camera_controller.gd")
const SelectionScript = preload("res://scripts/selection.gd")
const FogScript = preload("res://scripts/fog_of_war.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const NavigationScript = preload("res://scripts/navigation.gd")
const SettingsPanelScript = preload("res://scripts/settings_panel.gd")
const AudioManagerScript = preload("res://scripts/audio_manager.gd")
const DrillPanelScript = preload("res://scripts/drill_panel.gd")
const SelectionCardScript = preload("res://scripts/selection_card.gd")
const TANK_SCENE = preload("res://units/tank.tscn")
const EXPLORER_SCENE = preload("res://units/explorer.tscn")
const MAIN_SCENE = preload("res://scenes/main.tscn")
const APP_SCENE = preload("res://scenes/app.tscn")

var _passes: int = 0
var _failures: int = 0
var _last_died_unit = null

var _finished: bool = false

# Guard. OS.set_exit_code does not exist in Godot 4.7.2 (GDScript parse error),
# so the guard is this: when the engine ends the process before the summary
# (e.g. --quit-after cuts the run at a few frames), the root node receives
# NOTIFICATION_EXIT_TREE while _finished is still false, and quit(2) becomes the
# exit code. Verified: --quit-after 5 exits 2; a finished run exits 0 or 1.
func _notification(what: int) -> void:
    if what == NOTIFICATION_EXIT_TREE and not _finished and get_tree() != null:
        get_tree().quit(2)

func _ready() -> void:
    print("=== VETA E8 test suite ===")
    _test_economy()
    _test_combat_damage_and_death()
    _test_forge_destruction_game_over()
    _test_enemy_forge_destruction_victory()
    _test_enemy_wave()
    _test_unit_movement()
    _test_camera_zoom_and_limits()
    _test_build_placement_validation()
    _test_control_groups()
    _test_unit_pick_collision()
    _test_build_ui_placement_mode()
    _test_hud_net_rates()
    _test_drill_rate_shared()
    _test_extraction_team_network()
    await _test_drill_panel()
    await _test_drill_panel_layout()
    await _test_selection_structures()
    _test_construction_rules()
    await _test_construction_world()
    await _test_selection_card()
    _test_audio_buses()
    _test_audio_streams()
    _test_audio_loop_flags()
    _test_audio_playback_headless()
    _test_audio_mute_and_master()
    await _test_audio_game_hooks()
    _test_fog_reveal_states()
    _test_fog_hides_enemies()
    await _test_minimap()
    await _test_navigation_bake()
    await _test_unit_paths_around_pit()
    await _test_separation_same_destination()
    await _test_group_spread_destinations()
    await _test_repath_on_new_destination()
    await _test_collision_hundred_at_one_point()
    await _test_stress_same_exact_point()
    await _test_collision_crossing_groups()
    await _test_attacker_keeps_range()
    await _test_resting_units_yield()
    _test_menu_before_world()
    await _test_start_builds_world()
    await _test_esc_pause_and_resume()
    await _test_settings_apply_and_persist()
    await _test_restart_clean_game()
    await _test_end_screen_retry_and_menu()
    print("=== SUMMARY: %d passed, %d failed ===" % [_passes, _failures])
    _finished = true
    get_tree().paused = false
    await get_tree().process_frame
    get_tree().quit(0 if _failures == 0 else 1)

# --- economy regressions -------------------------------------------------

func _test_economy() -> void:
    print("-- economy --")
    var economy = EconomyScript.new()
    var manager = BuildManagerScript.new()
    manager.economy = economy

    _assert(economy.ore == 300 and economy.energy == 200, "initial resources")

    var vein = OreVeinScript.new()
    vein.reserve = 100
    vein.extraction_rate = 10.0
    var placed = manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), vein, 0, false, true)
    _assert(placed, "drill placement succeeded")
    _assert(economy.ore == 250, "drill cost deducted")

    var placed_relay = manager.place_structure(StructureScript.Type.RELAY, Vector3(5, 0, 0), null, 0, false, true)
    _assert(placed_relay, "relay placement succeeded")

    manager.tick(1.0)
    _assert(economy.ore == 260, "ore after first tick")
    _assert(economy.energy == 195, "energy after first tick")

    var vein2 = OreVeinScript.new()
    vein2.reserve = 100
    vein2.extraction_rate = 10.0
    var placed2 = manager.place_structure(StructureScript.Type.DRILL, Vector3(500, 0, 0), vein2, 0, false, true)
    _assert(placed2, "second drill placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 225, "ore after out-of-network drill tick")
    _assert(economy.energy == 185, "energy after out-of-network drill tick")

    var placed_refinery = manager.place_structure(StructureScript.Type.REFINERY, Vector3(2, 0, 0), null, 0, false, true)
    _assert(placed_refinery, "refinery placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 165, "ore after refinery boost tick")
    _assert(economy.energy == 173, "energy after refinery boost tick")

    var placed_solar = manager.place_structure(StructureScript.Type.SOLAR, Vector3(0, 0, 5), null, 0, false, true)
    _assert(placed_solar, "solar placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 165, "ore after solar tick")
    _assert(economy.energy == 176, "energy after solar tick")

    var small_vein = OreVeinScript.new()
    small_vein.reserve = 5
    small_vein.extraction_rate = 10.0
    var placed_small = manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), small_vein, 0, false, true)
    _assert(placed_small, "small vein drill placement succeeded")
    manager.tick(1.0)
    _assert(small_vein.is_depleted(), "small vein depleted after extraction")

    economy.ore = 0
    var fail_place = manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), null)
    _assert(not fail_place, "building blocked when insufficient ore")

    for s in manager.structures:
        if is_instance_valid(s):
            s.free()
    manager.free()
    economy.free()
    for v in [vein, vein2, small_vein]:
        if is_instance_valid(v):
            v.free()

# --- combat --------------------------------------------------------------

func _test_combat_damage_and_death() -> void:
    print("-- combat --")
    var unit = TANK_SCENE.instantiate()
    add_child(unit)
    unit.died.connect(_on_unit_died)

    var full: int = unit.max_health
    unit.take_damage(50)
    _assert(unit.current_health == full - 50, "unit loses health when damaged")

    unit.take_damage(full * 10)
    _assert(unit.current_health == 0, "unit health floors at zero")
    _assert(_last_died_unit == unit, "unit emits died when health reaches zero")

    if is_instance_valid(unit):
        unit.free()

func _on_unit_died(unit) -> void:
    _last_died_unit = unit

# --- win / lose ----------------------------------------------------------

func _test_forge_destruction_game_over() -> void:
    print("-- forge / game over --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    var player_forge = main.player_forge
    _assert(player_forge != null, "player forge exists")
    if player_forge == null:
        main.queue_free()
        return

    var ore_before: int = main.economy.ore
    var energy_before: int = main.economy.energy
    main._process(1.0)
    _assert(main.economy.ore > ore_before, "slice drills produce ore over a tick")
    _assert(main.economy.energy > energy_before, "slice forges outproduce drill draw")

    player_forge.take_damage(100)
    _assert(player_forge.health == 900, "forge loses health when damaged")

    player_forge.take_damage(2000)
    _assert(main._game_over, "forge destruction triggers game_over")
    _assert(get_tree().paused, "game_over pauses the tree")
    var result = main.get_node_or_null("GameOver/ResultLabel")
    _assert(result != null and "DERROTA" in result.text, "game_over shows the defeat cause")

    get_tree().paused = false
    main.queue_free()
    await get_tree().process_frame

func _test_enemy_forge_destruction_victory() -> void:
    print("-- enemy forge / victory --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    var enemy_forge = main.enemy_forge
    _assert(enemy_forge != null, "enemy forge exists")
    if enemy_forge == null:
        main.queue_free()
        return

    enemy_forge.take_damage(5000)
    var result = main.get_node_or_null("GameOver/ResultLabel")
    _assert(result != null and "VICTORIA" in result.text, "enemy forge destruction is a victory")

    get_tree().paused = false
    main.queue_free()
    await get_tree().process_frame

# --- enemy AI ------------------------------------------------------------

func _test_enemy_wave() -> void:
    print("-- enemy AI --")
    var forge = ForgeScript.new(0)
    forge.name = "WaveTargetForge"
    add_child(forge)

    var spawn_node = Node3D.new()
    spawn_node.name = "EnemySpawn"
    spawn_node.position = Vector3(10, 0, 0)
    add_child(spawn_node)

    var ai = EnemyAIScript.new()
    ai.wave_interval = 3.0
    ai.spawn_point = spawn_node
    ai.spawn_parent = self
    ai.target_forge = forge
    add_child(ai)

    var before := get_children()
    var spawned: Array = []
    ai._process(3.1)
    for child in get_children():
        if not before.has(child):
            spawned.append(child)

    _assert(spawned.size() == 3, "wave spawns 3 units")
    var all_enemy := true
    var all_target := true
    for unit in spawned:
        if unit.team != 1:
            all_enemy = false
        if unit.attack_target != forge:
            all_target = false
    _assert(all_enemy, "wave units belong to the enemy team")
    _assert(all_target, "wave units target the player forge")

    for unit in spawned:
        if is_instance_valid(unit):
            unit.free()
    ai.free()
    forge.free()
    spawn_node.free()

# --- movement ------------------------------------------------------------

func _test_unit_movement() -> void:
    print("-- movement --")
    var mover = EXPLORER_SCENE.instantiate()
    add_child(mover)
    var target := Vector3(10, 0, 0)
    var start_dist: float = mover.global_position.distance_to(target)
    mover.move_to(target)
    mover._physics_process(1.0)
    var end_dist: float = mover.global_position.distance_to(target)
    _assert(end_dist < start_dist, "unit moves closer to target on physics process")
    if is_instance_valid(mover):
        mover.free()

# --- camera --------------------------------------------------------------

func _test_camera_zoom_and_limits() -> void:
    print("-- camera --")
    var cam = CameraScript.new()
    cam.map_limit = 56.0
    add_child(cam)

    cam.height = 500.0
    _assert(is_equal_approx(cam.height, 90.0), "camera zoom clamps at 90 m")
    cam.height = 1.0
    _assert(is_equal_approx(cam.height, 25.0), "camera zoom clamps at 25 m")
    cam.height = 60.0
    _assert(is_equal_approx(cam.height, 60.0), "camera zoom accepts an in-range value")

    # The camera sits `height` metres above its focus, so the view ray has the
    # fixed tactical pitch.
    _assert(absf(cam.global_position.y - cam.height) < 0.05, "camera height is the vertical distance to the focus")
    var view_dir: Vector3 = (cam.focus - cam.global_position).normalized()
    var pitch: float = rad_to_deg(asin(clampf(-view_dir.y, -1.0, 1.0)))
    _assert(absf(pitch - 52.0) < 0.5, "camera keeps the 52 degree pitch")

    cam.set_focus(Vector3(500, 0, -500))
    _assert(is_equal_approx(cam.focus.x, 56.0) and is_equal_approx(cam.focus.z, -56.0), "camera focus clamps to the map limits")

    cam.zoom_by(-40.0)
    _assert(is_equal_approx(cam.height, 90.0), "wheel zoom out clamps at 90 m")
    cam.zoom_by(40.0)
    _assert(is_equal_approx(cam.height, 25.0), "wheel zoom in clamps at 25 m")

    cam.queue_free()

# --- building placement --------------------------------------------------

func _test_build_placement_validation() -> void:
    print("-- build placement --")
    var economy = EconomyScript.new()
    economy.ore = 300
    economy.energy = 200
    var manager = BuildManagerScript.new()
    manager.economy = economy
    add_child(manager)

    var vein = OreVeinScript.new()
    vein.reserve = 500
    add_child(vein)
    vein.global_position = Vector3(0, 0, 0)

    var off_vein: Dictionary = manager.validate_placement(StructureScript.Type.DRILL, Vector3(30, 0, 30))
    _assert(not off_vein["ok"], "drill placement off a vein is rejected")
    _assert("veta" in String(off_vein["reason"]).to_lower(), "off-vein rejection explains the vein requirement")

    var out_of_map: Dictionary = manager.validate_placement(StructureScript.Type.SOLAR, Vector3(80, 0, 0))
    _assert(not out_of_map["ok"], "placement outside the map is rejected")

    var on_vein: Dictionary = manager.validate_placement(StructureScript.Type.DRILL, Vector3(2, 0, 1))
    _assert(on_vein["ok"], "drill placement on a vein is accepted")
    _assert(on_vein["position"] == vein.global_position, "drill placement snaps to the vein centre")

    var built: Dictionary = manager.place_structure_checked(StructureScript.Type.DRILL, Vector3(2, 0, 1), 0)
    _assert(built["ok"], "checked placement builds the drill")
    _assert(economy.ore == 250, "checked placement deducts the drill cost")

    var duplicate: Dictionary = manager.validate_placement(StructureScript.Type.DRILL, Vector3(1, 0, 0))
    _assert(not duplicate["ok"], "a second drill on the same vein is rejected")

    economy.ore = 10
    var poor: Dictionary = manager.validate_placement(StructureScript.Type.SOLAR, Vector3(12, 0, 12))
    _assert(not poor["ok"], "unaffordable placement is rejected")
    _assert("mena" in String(poor["reason"]).to_lower(), "unaffordable rejection states the ore cost")

    var refused: Dictionary = manager.place_structure_checked(StructureScript.Type.SOLAR, Vector3(12, 0, 12), 0)
    _assert(not refused["ok"] and economy.ore == 10, "refused placement does not spend ore")

    for s in manager.structures:
        if is_instance_valid(s):
            s.free()
    manager.free()
    economy.free()
    if is_instance_valid(vein):
        vein.free()

# --- control groups ------------------------------------------------------

func _test_control_groups() -> void:
    print("-- control groups --")
    var first = EXPLORER_SCENE.instantiate()
    var second = EXPLORER_SCENE.instantiate()
    add_child(first)
    add_child(second)

    var selector = SelectionScript.new()
    add_child(selector)
    selector._set_selection([first, second])
    selector.assign_group(2)
    selector._set_selection([])
    _assert(selector.selected_units.is_empty(), "selection clears before group recall")

    selector.recall_group(2)
    _assert(selector.selected_units.size() == 2, "Ctrl+2 group recalls both units")

    second.current_health = 0
    selector.recall_group(2)
    _assert(selector.selected_units.size() == 1 and selector.selected_units[0] == first, "dead units drop out of a control group")

    selector._set_selection([])
    selector.queue_free()
    if is_instance_valid(first):
        first.free()
    if is_instance_valid(second):
        second.free()

# --- pickable units -------------------------------------------------------

func _test_unit_pick_collision() -> void:
    print("-- unit picking --")
    var unit = EXPLORER_SCENE.instantiate()
    add_child(unit)
    var pick = unit.get_node_or_null("Pick")
    _assert(pick is StaticBody3D, "unit has a pickable StaticBody3D")
    _assert(pick != null and pick.collision_layer == 1, "unit pick body is on the cursor layer")
    var shape = pick.get_node_or_null("Shape")
    _assert(shape is CollisionShape3D and shape.shape is BoxShape3D, "unit pick body carries a box shape")
    if is_instance_valid(unit):
        unit.free()

# --- HUD / build menu -----------------------------------------------------

func _test_build_ui_placement_mode() -> void:
    print("-- build menu --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)

    _assert(main._build_buttons.size() == 4, "build menu exposes drill, relay, refinery and solar")
    main._on_build_pressed(StructureScript.Type.SOLAR)
    _assert(main._placing_type == StructureScript.Type.SOLAR, "build button enters placement mode")
    _assert(main._ghost != null and is_instance_valid(main._ghost), "placement mode creates a ghost preview")
    _assert(main.selection != null and not main.selection.input_enabled, "selection is paused while placing")

    main._cancel_placement()
    _assert(main._placing_type == -1, "cancel leaves placement mode")
    _assert(main._ghost == null, "cancel removes the ghost preview")
    _assert(main.selection.input_enabled, "selection resumes after cancel")

    main.queue_free()

func _test_hud_net_rates() -> void:
    print("-- hud rates --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    main._refresh_hud()
    var rates: Dictionary = main._compute_rates()
    _assert(is_equal_approx(rates["ore"], 10.0), "HUD ore rate is the true drill output")
    _assert(is_equal_approx(rates["energy"], 5.0), "HUD energy rate nets forge output against drill draw")
    _assert(main._hud_ore.text == "300" and main._hud_ore_rate.text == "+10.0/s", "HUD ore line shows amount and net rate")
    _assert(main._hud_energy.text == "200" and main._hud_energy_rate.text == "+5.0/s", "HUD energy line shows amount and net rate")
    _assert("OLEADA" in main._hud_wave.text, "HUD shows the wave countdown")
    main.queue_free()

# --- E8 drill panel and structure selection -----------------------------

func _player_drill(main) -> Node:
    for s in main.build_manager.structures:
        if is_instance_valid(s) and s.has_method("is_drill") and s.is_drill() and s.team == 0:
            return s
    return null

func _test_drill_rate_shared() -> void:
    print("-- drill rate (shared) --")
    var economy = EconomyScript.new()
    var vein = OreVeinScript.new()
    vein.reserve = 600
    vein.extraction_rate = 2.0
    var drill = StructureScript.new(StructureScript.Type.DRILL, vein)
    drill.placement = Vector3.ZERO
    var relay = StructureScript.new(StructureScript.Type.RELAY)
    relay.placement = Vector3(5, 0, 0)
    var refinery = StructureScript.new(StructureScript.Type.REFINERY)
    refinery.placement = Vector3(3, 0, 0)

    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, relay]), 2.0), "in-network drill rate is the vein rate x 1.0")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill]), 1.0), "out-of-network drill runs at 50%")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, relay, refinery]), 3.0), "a refinery in radius multiplies the drill rate by 1.5")
    economy.energy = 0
    _assert(drill.net_extraction_rate(economy, [drill, relay]) == 0.0, "a drill without energy has rate 0")
    economy.energy = 200
    vein.reserve = 0
    _assert(drill.net_extraction_rate(economy, [drill, relay]) == 0.0, "an empty vein has rate 0")
    vein.reserve = 600
    economy.ore = 0
    drill.process_tick(1.0, economy, [drill, relay])
    _assert(economy.ore == 2, "the economy tick grants the same rate the panel shows")

    drill.free()
    relay.free()
    refinery.free()
    vein.free()
    economy.free()

func _test_extraction_team_network() -> void:
    print("-- extraction network by team --")
    var economy = EconomyScript.new()
    var vein = OreVeinScript.new()
    vein.reserve = 600
    vein.extraction_rate = 2.0
    var drill = StructureScript.new(StructureScript.Type.DRILL, vein)
    drill.placement = Vector3.ZERO
    drill.team = 0
    var enemy_drill = StructureScript.new(StructureScript.Type.DRILL, vein)
    enemy_drill.placement = Vector3.ZERO
    enemy_drill.team = 1
    var own_relay = StructureScript.new(StructureScript.Type.RELAY)
    own_relay.placement = Vector3(5, 0, 0)
    own_relay.team = 0
    var enemy_relay = StructureScript.new(StructureScript.Type.RELAY)
    enemy_relay.placement = Vector3(5, 0, 0)
    enemy_relay.team = 1
    var own_refinery = StructureScript.new(StructureScript.Type.REFINERY)
    own_refinery.placement = Vector3(3, 0, 0)
    own_refinery.team = 0
    var enemy_refinery = StructureScript.new(StructureScript.Type.REFINERY)
    enemy_refinery.placement = Vector3(3, 0, 0)
    enemy_refinery.team = 1

    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, enemy_relay]), 1.0), "an enemy repeater in radius does not network a player drill (stays at 50%)")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, own_relay]), 2.0), "an own repeater in radius networks the player drill")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, enemy_refinery]), 1.0), "an enemy refinery in radius does not multiply a player drill")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, own_relay, enemy_refinery]), 2.0), "an enemy refinery next to an own repeater adds no bonus")
    _assert(is_equal_approx(drill.net_extraction_rate(economy, [drill, own_relay, own_refinery]), 3.0), "an own refinery in radius multiplies the networked drill by 1.5")
    _assert(is_equal_approx(enemy_drill.net_extraction_rate(economy, [enemy_drill, own_relay]), 1.0), "an enemy drill does not use the player's repeater")
    _assert(is_equal_approx(enemy_drill.net_extraction_rate(economy, [enemy_drill, own_refinery]), 1.0), "an enemy drill does not use the player's refinery")
    _assert(is_equal_approx(enemy_drill.net_extraction_rate(economy, [enemy_drill, enemy_relay]), 2.0), "an enemy drill is networked by its own team's repeater")

    drill.free()
    enemy_drill.free()
    own_relay.free()
    enemy_relay.free()
    own_refinery.free()
    enemy_refinery.free()
    vein.free()
    economy.free()

func _test_drill_panel() -> void:
    print("-- drill panel --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    await get_tree().process_frame
    var drill = _player_drill(main)
    var panel = main.drill_panel
    _assert(drill != null and panel != null, "the world has a player drill and a drill panel")
    if drill == null or panel == null:
        main.queue_free()
        return

    _assert(not panel.visible, "the drill panel stays hidden with nothing selected")
    var vein = drill.linked_vein
    vein.reserve = 600
    vein.extraction_rate = 2.0
    main.selection.select_structure(drill)
    _assert(panel.visible, "selecting a drill shows the panel")
    _assert(panel.reserve_label.text == "600", "the panel shows the vein reserve")
    _assert(panel.rate_label.text == "2.0 mena/s", "the panel shows the real extraction rate")
    _assert(panel.time_label.text == "05:00", "reserve 600 at 2.0/s depletes in 05:00")
    _assert(panel.format_mmss(125.0) == "02:05", "mm:ss formats seconds with two digits")

    main.build_manager.place_structure(StructureScript.Type.REFINERY, Vector3(-33, 0, 3), null, 0, true)
    panel.refresh_now()
    _assert(panel.rate_label.text == "3.0 mena/s" and panel.time_label.text == "03:20", "a refinery in radius raises the rate and shortens the depletion")

    main.economy.energy = 0
    panel.refresh_now()
    _assert(panel.rate_label.text == "0.0 mena/s" and panel.time_label.text == "—", "without energy the rate is 0 and the time is an em dash")
    _assert("energ" in panel.status_label.text.to_lower(), "the panel says the drill has no energy")
    main.economy.energy = 200

    # Out of network: the anchor moves beyond every relay, refinery and forge radius.
    drill.placement = Vector3(0, 0, 45)
    drill.global_position = Vector3(0, 0, 45)
    panel.refresh_now()
    _assert(panel.rate_label.text == "1.0 mena/s", "an out-of-network drill shows the 50% rate")
    _assert("fuera de red" in panel.status_label.text.to_lower(), "the panel says the drill is out of network")
    drill.placement = Vector3(-30, 0, 0)
    drill.global_position = Vector3(-30, 0, 0)

    vein.reserve = 0
    panel.refresh_now()
    _assert(panel.reserve_label.text == "0" and panel.time_label.text == "agotada", "a depleted vein shows reserve 0 and agotada")

    vein.reserve = 600
    vein.extraction_rate = 2.0
    panel.refresh_now()
    vein.reserve = 300
    panel._process(0.1)
    _assert(panel.reserve_label.text == "600", "the panel holds its values between 5 Hz refreshes")
    panel._process(0.15)
    _assert(panel.reserve_label.text == "300", "the panel refreshes after 0.2 s (5 Hz)")
    _assert(is_equal_approx(DrillPanelScript.REFRESH_INTERVAL, SelectionCardScript.REFRESH_INTERVAL), "the drill panel and the selection card refresh at the same rate")

    main.pause_game()
    _assert(not panel.is_visible_in_tree(), "pause hides the drill panel")
    main.resume_game()
    _assert(panel.is_visible_in_tree(), "resume brings the drill panel back")

    main.selection.select_units([])
    _assert(not panel.visible, "deselecting hides the drill panel")
    main.queue_free()
    await get_tree().process_frame

func _test_drill_panel_layout() -> void:
    print("-- drill panel layout --")
    var panel = DrillPanelScript.new()
    add_child(panel)
    await get_tree().process_frame
    # The panel starts hidden and containers do not sort hidden children: show it, as selecting a drill does.
    panel.visible = true
    # Worst values the panel can show: a two-digit rate (refinery x1.5 gives 15.0) and a reserve of 1200.
    panel.reserve_label.text = "1200"
    panel.rate_label.text = "15.0 mena/s"
    panel.time_label.text = "02:00"
    await get_tree().process_frame
    await get_tree().process_frame

    # Walk the whole subtree: the columns sit inside a GridContainer, not directly under the panel.
    var rects: Dictionary = {}
    var pending: Array = [panel]
    while not pending.is_empty():
        var node = pending.pop_back()
        for child in node.get_children():
            pending.append(child)
        if node is Label and node.text != "":
            rects[node.text] = Rect2(node.get_global_position() - panel.get_global_position(), node.get_combined_minimum_size())
    _assert(rects.has("15.0 mena/s") and rects["15.0 mena/s"].size.x > 60.0, "the layout measures the rate text (guard against an empty measurement)")
    var names: Array = rects.keys()
    for i in range(names.size()):
        var rect: Rect2 = rects[names[i]]
        _assert(rect.end.x <= DrillPanelScript.PANEL_SIZE.x, "'%s' stays inside the panel width" % names[i])
        for j in range(i + 1, names.size()):
            _assert(not rect.intersects(rects[names[j]]), "'%s' does not overlap '%s'" % [names[i], names[j]])
    panel.queue_free()
    await get_tree().process_frame

func _test_selection_structures() -> void:
    print("-- structure selection --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    await get_tree().process_frame
    var drill = _player_drill(main)
    var tank = main.get_node_or_null("World/PlayerTank")
    var cam = main.camera
    _assert(drill != null and tank != null and cam != null, "the world has a drill, a player tank and a camera")
    if drill == null or tank == null or cam == null:
        main.queue_free()
        return

    var pick = drill.get_node_or_null("Pick")
    _assert(pick is StaticBody3D and pick.collision_layer == 1, "structures carry a pick body on the cursor layer")

    var drill_screen: Vector2 = cam.unproject_position(drill.global_position + Vector3(0, 2.0, 0))
    main.selection._select_at(drill_screen)
    _assert(main.selection.selected_structure == drill, "clicking an own drill selects it")
    _assert(main.selection.selected_units.is_empty(), "a selected structure holds no units")

    var tank_screen: Vector2 = cam.unproject_position(tank.global_position + Vector3(0, 1.0, 0))
    main.selection._select_at(tank_screen)
    _assert(main.selection.selected_units == [tank] and main.selection.selected_structure == null, "clicking a unit still selects the unit and drops the structure")

    main.selection._select_at(drill_screen)
    var ground: Vector2 = cam.unproject_position(Vector3(-50, 0, -50))
    main.selection._select_at(ground)
    _assert(main.selection.selected_structure == null and main.selection.selected_units.is_empty(), "clicking empty ground clears the selection")

    main.selection.select_units([tank])
    main.selection._issue_order(drill_screen, false)
    _assert(tank.has_move_target and absf(tank.move_target.y) < 0.01, "a right-click on a structure orders the ground under the cursor")
    _assert(main.selection.selected_units == [tank] and main.selection.selected_structure == null, "a right-click on a structure does not select it")

    main.queue_free()
    await get_tree().process_frame

# --- audio ---------------------------------------------------------------

func _audio() -> Node:
    return get_node_or_null("/root/AudioManager")

# --- E9 construction and selection card ----------------------------------

func _test_construction_rules() -> void:
    print("-- e9 construction rules --")
    var D = StructureScript.DATA
    _assert(D[StructureScript.Type.DRILL]["build_time"] == 8.0 and D[StructureScript.Type.RELAY]["build_time"] == 5.0 \
        and D[StructureScript.Type.REFINERY]["build_time"] == 10.0 and D[StructureScript.Type.SOLAR]["build_time"] == 6.0,
        "build times are drill 8 s, relay 5 s, refinery 10 s, solar 6 s")
    _assert(not D[StructureScript.Type.FORGE].has("build_time"), "the forge has no build time")

    var economy = EconomyScript.new()
    var manager = BuildManagerScript.new()
    manager.economy = economy
    var vein = OreVeinScript.new()
    vein.reserve = 1000
    vein.extraction_rate = 10.0
    var completed: Array = []
    manager.structure_completed.connect(func(s, t) -> void: completed.append([s, t]))

    # Paid placement starts a building site; the cost is paid up front.
    manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), vein)
    var drill = manager.structures[0]
    _assert(drill.under_construction and drill.build_fraction() == 0.0, "a paid placement starts at 0% under construction")
    _assert(economy.ore == 250, "the cost is paid when the work starts")
    _assert(completed.is_empty(), "no completion is announced at placement")

    # Relay site: an own relay in range does not give network while it is a site.
    manager.place_structure(StructureScript.Type.RELAY, Vector3(5, 0, 0))
    var relay = manager.structures[1]
    manager.place_structure(StructureScript.Type.REFINERY, Vector3(2, 0, 3))
    var refinery = manager.structures[2]
    manager.place_structure(StructureScript.Type.SOLAR, Vector3(0, 0, 5))
    var solar = manager.structures[3]
    var ore_before: int = economy.ore
    var energy_before: int = economy.energy
    manager.tick(4.0)
    _assert(drill.under_construction and absf(drill.build_fraction() - 0.5) < 0.001, "4 s into an 8 s drill is 50%")
    _assert(economy.ore == ore_before, "a drill under construction extracts nothing")
    _assert(economy.energy == energy_before, "sites under construction draw and give no energy")
    _assert(drill.net_extraction_rate(economy, manager.structures) == 0.0, "the site's net extraction rate is 0")
    _assert(not relay.provides_network() and not solar.provides_network(), "relay and solar give no network while building")
    _assert(StructureScript.compute_extraction_multiplier(drill, manager.structures) == 0.5, "no network and no refinery bonus while the neighbours are sites")
    _assert(relay.under_construction and refinery.under_construction, "relay (5 s) and refinery (10 s) are still sites at 4 s")

    manager.tick(1.0)
    _assert(not relay.under_construction and relay.provides_network(), "the relay completes at 5 s and gives network")
    _assert(drill.under_construction, "the drill is still a site at 5 s")
    manager.tick(1.0)
    _assert(not solar.under_construction, "the solar completes at 6 s")
    manager.tick(2.0)
    _assert(not drill.under_construction, "the drill completes at 8 s")
    var announced := 0
    for entry in completed:
        if entry[0] == drill:
            announced += 1
    _assert(announced == 1, "the drill announces its completion exactly once")
    manager.tick(1.0)
    announced = 0
    for entry in completed:
        if entry[0] == drill:
            announced += 1
    _assert(announced == 1, "completion is not announced again on later ticks")

    # After completion it works: the refinery is still a site, so network only (x1.0).
    ore_before = economy.ore
    manager.tick(1.0)
    _assert(economy.ore == ore_before + 10, "the finished drill extracts 10/s in network, no refinery bonus yet")
    manager.tick(1.0)
    _assert(not refinery.under_construction, "the refinery completes at 10 s")
    _assert(StructureScript.compute_extraction_multiplier(drill, manager.structures) == 1.5, "a finished refinery adds its x1.5 bonus")

    # Born built: free placement and instant build skip the obra (start map, enemy base).
    manager.place_structure(StructureScript.Type.DRILL, Vector3(40, 0, 40), vein, 1, true)
    _assert(not manager.structures[manager.structures.size() - 1].under_construction, "a free placement is born built")
    var forge = ForgeScript.new(0)
    _assert(not forge.get("under_construction") == true, "the forge is never a building site")

    for s in manager.structures:
        if is_instance_valid(s):
            s.free()
    forge.free()
    manager.free()
    economy.free()
    vein.free()

func _test_construction_world() -> void:
    print("-- e9 construction in the world --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    await get_tree().process_frame
    for s in main.build_manager.structures:
        _assert(not s.get("under_construction") == true, "start structure %s is born built" % String(s.name))
    var enemy_count := 0
    for s in main.build_manager.structures:
        if s.team == 1:
            enemy_count += 1
    _assert(enemy_count >= 3, "the enemy base (forge, drill, relay) exists and is operational")

    var check: Dictionary = main.build_manager.place_structure_checked(StructureScript.Type.DRILL, Vector3(-30, 0, 24), 0)
    _assert(check["ok"], "a second drill is placed on a free vein")
    var site = check.get("structure")
    if site == null:
        main.queue_free()
        return
    _assert(site.get_node_or_null("BuildBarFill") != null and site.get_node_or_null("BuildBarBack") != null, "a building site shows a progress bar")
    var body: MeshInstance3D = site.get_node("Pad")
    _assert(body.material_override.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and body.material_override.albedo_color.a < 1.0, "the site body is translucent")

    # HUD alert: percent from the real progress, rounded.
    site.build_progress = site.build_time * 0.62
    main._refresh_hud()
    _assert(main._hud_alert.text == "EN OBRA · POZO 62%", "the HUD alert reads EN OBRA · POZO 62%")
    _assert(main.construction_alert_text() == "EN OBRA · POZO 62%", "the alert text helper agrees")

    # Real frames advance the obra with game time.
    var before: float = site.build_progress
    for i in range(5):
        await get_tree().process_frame
    _assert(site.build_progress > before, "progress advances with game time in real frames")

    # Pause freezes it.
    main.pause_game()
    var frozen: float = site.build_progress
    for i in range(5):
        await get_tree().process_frame
    _assert(site.build_progress == frozen, "progress stops while paused")
    main.resume_game()

    # Completion: alert, audio hit, bar and translucency gone.
    var audio = main.audio
    if audio != null:
        audio.last_sfx = ""
    main.build_manager.tick(site.build_time)
    _assert(not site.under_construction, "the site completes")
    _assert(main._alert_text == "CONSTRUCCIÓN COMPLETA" and main._alert_timer > 0.0, "completion raises CONSTRUCCIÓN COMPLETA")
    main._refresh_hud()
    _assert(main._hud_alert.text == "CONSTRUCCIÓN COMPLETA", "the HUD shows CONSTRUCCIÓN COMPLETA")
    if audio != null:
        _assert(audio.last_sfx == "build_complete", "completion plays the build hit")
    await get_tree().process_frame
    _assert(site.get_node_or_null("BuildBarFill") == null, "the progress bar is gone once built")
    _assert(body.material_override.albedo_color.a == 1.0 and body.material_override.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "the finished structure is opaque")
    main._alert_timer = 0.0
    main._refresh_hud()
    _assert("EN OBRA" not in main._hud_alert.text, "no EN OBRA alert once nothing is under construction")
    main.queue_free()
    await get_tree().process_frame

func _test_selection_card() -> void:
    print("-- e9 selection card --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    await get_tree().process_frame
    var card = main.selection_card
    var tank = main.get_node_or_null("World/PlayerTank")
    var explorer = main.get_node_or_null("World/PlayerExplorer")
    var drill = _player_drill(main)
    _assert(card != null and tank != null and explorer != null and drill != null, "the world has the card, units and a drill")
    if card == null or tank == null or explorer == null or drill == null:
        main.queue_free()
        return

    _assert(not card.visible, "the card is hidden with nothing selected")

    # One unit: fields read from the live node.
    main.selection.select_units([tank])
    _assert(card.visible and card.title_label.text == "TANQUE", "one unit shows its type")
    _assert(card.health_label.text == "%d/%d" % [tank.current_health, tank.max_health], "one unit shows health a/b")
    _assert(card.stats_label.text == "DAÑO %d  ·  ALCANCE %.1f m" % [tank.damage, tank.attack_range], "one unit shows damage and range from the node")
    _assert(card.state_label.text == "quieta", "an idle unit reads quieta")
    tank.has_move_target = true
    card.refresh_now()
    _assert(card.state_label.text == "en movimiento", "a unit with a move order reads en movimiento")
    tank.attack_target = main.get_node_or_null("World/EnemyTank")
    card.refresh_now()
    _assert(card.state_label.text == "atacando", "a unit with a target reads atacando")
    tank.attack_target = null
    tank.has_move_target = false
    tank.current_health = 50
    card.refresh_now()
    _assert(card.health_label.text == "50/200", "the card follows damage taken")
    _assert(absf(card._bar_fill.size.x - card.BAR_SIZE.x * 0.25) < 0.01, "the health bar fill is 25% at 50/200")
    tank.current_health = tank.max_health

    # Several units: count per type and aggregate health.
    var tank2 = main._spawn_unit("tank", 0, Vector3(-25, 0, 7), "ExtraTank")
    await get_tree().process_frame
    main.selection.select_units([tank, tank2, explorer])
    _assert(card.title_label.text == "3 UNIDADES", "a group shows its size")
    _assert(card.stats_label.text == "2 TANQUE  ·  1 EXPLORADOR", "a group shows the count per type")
    _assert(card.health_label.text == "%d/%d" % [tank.current_health + tank2.current_health + explorer.current_health, tank.max_health + tank2.max_health + explorer.max_health], "a group shows the aggregate health")

    # Structure: status from the real state.
    main.selection.select_structure(drill)
    _assert(card.visible and card.title_label.text == "POZO", "a structure shows its type")
    _assert(card.stats_label.text == "operativa", "a finished drill in network is operativa")
    main.economy.energy = 0
    card.refresh_now()
    _assert(card.stats_label.text == "sin energía", "without energy the drill reads sin energía")
    main.economy.energy = 200
    var old_pos: Vector3 = drill.placement
    drill.placement = Vector3(0, 0, 45)
    card.refresh_now()
    _assert(card.stats_label.text == "fuera de red", "a drill beyond every provider reads fuera de red")
    drill.placement = old_pos
    var site: Dictionary = main.build_manager.place_structure_checked(StructureScript.Type.SOLAR, Vector3(12, 0, 12), 0)
    main.selection.select_structure(site["structure"])
    _assert(card.title_label.text == "SOLAR" and card.stats_label.text == "en obra 0%", "a building site reads en obra 0%")
    site["structure"].build_progress = 3.0
    card.refresh_now()
    _assert(card.stats_label.text == "en obra 50%" and card.health_label.text == "50%", "a site at 3 s of 6 reads en obra 50%")
    main.build_manager.tick(10.0)
    card.refresh_now()
    _assert(card.stats_label.text == "operativa", "a finished site reads operativa")

    # Hidden in pause and with the HUD.
    main.pause_game()
    _assert(not card.is_visible_in_tree(), "pause hides the card")
    main.resume_game()
    _assert(card.is_visible_in_tree(), "resume brings the card back")
    main.selection.select_units([])
    _assert(not card.visible, "deselecting hides the card")
    main.queue_free()
    await get_tree().process_frame

func _test_audio_buses() -> void:
    print("-- audio buses --")
    var audio = _audio()
    _assert(audio != null, "AudioManager autoload exists")
    if audio == null:
        return
    _assert(AudioServer.get_bus_index("Master") == 0, "Master bus is the engine default at index 0")
    var music_index := AudioServer.get_bus_index("Music")
    var sfx_index := AudioServer.get_bus_index("SFX")
    _assert(music_index > 0, "Music bus exists")
    _assert(sfx_index > 0, "SFX bus exists")
    _assert(AudioServer.get_bus_send(music_index) == "Master", "Music bus feeds Master")
    _assert(AudioServer.get_bus_send(sfx_index) == "Master", "SFX bus feeds Master")
    # The music bed sits below 0 dB, and an alert must duck it 6 dB further.
    audio.clear_duck()
    var base_db := AudioServer.get_bus_volume_db(music_index)
    audio.duck_seconds(0.5)
    _assert(is_equal_approx(AudioServer.get_bus_volume_db(music_index), base_db - 6.0), "an alert ducks the Music bus by 6 dB")
    audio.clear_duck()
    _assert(is_equal_approx(AudioServer.get_bus_volume_db(music_index), base_db), "the music returns to its base level")

func _test_audio_streams() -> void:
    print("-- audio streams --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for stream checks")
        return
    var expected := [
        "hud_click", "build_complete", "drill_loop", "tank_shot", "artillery_shot",
        "unit_death", "wave_alarm", "victory", "defeat", "ambient_loop",
    ]
    var missing: Array = []
    for stream_name in expected:
        if not audio.streams.has(stream_name):
            missing.append(stream_name)
    _assert(missing.is_empty(), "the nine effects and the ambient bed are generated")
    _assert(audio.stream_names().size() >= 9, "at least nine non-empty streams exist")

    var all_valid := true
    for stream_name in audio.streams:
        var stream: AudioStreamWAV = audio.streams[stream_name]
        if not (stream is AudioStreamWAV):
            all_valid = false
            continue
        if stream.data.is_empty() or stream.format != AudioStreamWAV.FORMAT_16_BITS or stream.mix_rate != 44100:
            all_valid = false
    _assert(all_valid, "every stream is PCM 16-bit at 44.1 kHz with sample data")

    var click: AudioStreamWAV = audio.streams.get("hud_click")
    _assert(click != null and absf(float(click.data.size() / 2) / 44100.0 - 0.04) < 0.002, "the HUD click is 40 ms long")

func _test_audio_loop_flags() -> void:
    print("-- audio loops --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for loop checks")
        return
    var drill: AudioStreamWAV = audio.streams.get("drill_loop")
    var ambient: AudioStreamWAV = audio.streams.get("ambient_loop")
    _assert(drill != null and drill.loop_mode == AudioStreamWAV.LOOP_FORWARD, "drill loop uses LOOP_FORWARD")
    _assert(drill != null and drill.loop_end > 0 and drill.loop_end == drill.data.size() / 2, "drill loop_end covers the whole stream")
    _assert(drill != null and absf(float(drill.loop_end) / 44100.0 - 1.0) < 0.001, "drill loop is one second")
    _assert(ambient != null and ambient.loop_mode == AudioStreamWAV.LOOP_FORWARD, "ambient bed uses LOOP_FORWARD")
    _assert(ambient != null and ambient.loop_end > 0 and ambient.loop_end == ambient.data.size() / 2, "ambient loop_end covers the whole stream")
    _assert(ambient != null and absf(float(ambient.loop_end) / 44100.0 - 16.0) < 0.001, "ambient bed is exactly 16 s")

func _test_audio_playback_headless() -> void:
    print("-- audio playback --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for playback")
        return
    audio.stop_loop()
    audio.last_sfx = ""
    var before: int = audio.sfx_count
    _assert(audio.play_sfx("hud_click"), "playing an SFX succeeds with the dummy driver")
    _assert(audio.sfx_count == before + 1 and audio.last_sfx == "hud_click", "play_sfx records the last effect")
    var player: AudioStreamPlayer = audio._sfx_players[0]
    _assert(player.stream is AudioStreamWAV, "the SFX pool receives the generated stream")
    _assert(audio.play_loop("drill_loop") and audio.current_loop == "drill_loop", "the drill loop starts")
    audio.stop_loop()
    _assert(audio.current_loop == "", "the drill loop stops")

func _test_audio_mute_and_master() -> void:
    print("-- audio mute / master --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for mute checks")
        return
    audio.set_muted(false)
    audio.adjust_master(10)
    _assert(not audio.muted and not AudioServer.is_bus_mute(0), "Master starts unmuted")

    var mute_key := InputEventKey.new()
    mute_key.pressed = true
    mute_key.keycode = KEY_M
    audio._unhandled_input(mute_key)
    _assert(audio.muted and AudioServer.is_bus_mute(0), "M mutes the Master bus")
    audio._unhandled_input(mute_key)
    _assert(not audio.muted and not AudioServer.is_bus_mute(0), "M unmutes the Master bus")

    var minus_key := InputEventKey.new()
    minus_key.pressed = true
    minus_key.keycode = KEY_MINUS
    audio._unhandled_input(minus_key)
    _assert(audio.master_level == 9, "minus lowers Master one 10% step")
    _assert(absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.9)) < 0.01, "Master volume follows the 10% step")
    var plus_key := InputEventKey.new()
    plus_key.pressed = true
    plus_key.keycode = KEY_PLUS
    audio._unhandled_input(plus_key)
    _assert(audio.master_level == 10, "plus raises Master back to full")

    audio.adjust_master(-10)
    _assert(audio.master_level == 0 and audio.muted and AudioServer.is_bus_mute(0), "the bottom step mutes Master")
    audio.adjust_master(10)
    _assert(audio.master_level == 10 and not audio.muted, "the top step restores full volume")

func _test_audio_game_hooks() -> void:
    print("-- audio hooks --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for game hooks")
        return
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    _assert(main.audio == audio, "main binds the AudioManager autoload")

    var tank = main.get_node_or_null("World/PlayerTank")
    _assert(tank != null and tank.fired.is_connected(Callable(main, "_on_unit_fired")), "player unit fire is wired to audio")
    _assert(main.enemy_ai.wave_spawned.is_connected(Callable(main, "_on_wave_spawned")), "the enemy wave signal is wired to audio")
    _assert(main.selection.selection_changed.is_connected(Callable(main, "_on_selection_changed")), "HUD selection ticks are wired to audio")

    audio.last_sfx = ""
    main._on_build_pressed(StructureScript.Type.SOLAR)
    _assert(audio.last_sfx == "hud_click", "a build-menu click ticks")
    main._cancel_placement()

    audio.last_sfx = ""
    var built: Dictionary = main.build_manager.place_structure_checked(StructureScript.Type.SOLAR, Vector3(12, 0, 12), 0)
    _assert(built["ok"], "test solar is placed on open ground")
    # E9: the hit moved from "placed" to "completed". Placing starts the obra.
    _assert(audio.last_sfx != "build_complete", "placing a structure does not play the completion hit yet")
    main.build_manager.tick(StructureScript.DATA[StructureScript.Type.SOLAR]["build_time"] + 0.1)
    _assert(audio.last_sfx == "build_complete", "a finished build plays the completion hit")

    main._sync_drill_audio()
    _assert(audio.current_loop == "drill_loop", "the starting drill runs the extraction loop")

    var spawned: Array = main.enemy_ai.spawn_wave()
    _assert(spawned.size() == 3, "the wave spawns three units")
    _assert(audio.last_sfx == "wave_alarm", "an enemy wave plays the two-tone alarm")
    _assert(audio.is_music_ducked(), "the wave alarm ducks the music bed")

    # Real shot: put the player tank in range of the enemy tank and step combat.
    var enemy = main.get_node_or_null("World/EnemyTank")
    if enemy != null and tank != null:
        tank.global_position = enemy.global_position + Vector3(2.0, 0, 0)
        tank.attack_timer = 0.0
        tank.attack_target = enemy
        audio.last_sfx = ""
        tank._physics_process(0.016)
        _assert(audio.last_sfx == "tank_shot", "a tank shot plays its cannon")
        audio.last_sfx = ""
        enemy.take_damage(10000)
        _assert(audio.last_sfx == "unit_death", "a destroyed unit plays the explosion")

    main.enemy_forge.take_damage(5000)
    _assert(audio.last_sfx == "victory", "destroying the enemy forge plays the victory sting")
    _assert(audio.is_music_ducked(), "the end screen keeps the music ducked")

    get_tree().paused = false
    for unit in spawned:
        if is_instance_valid(unit):
            unit.free()
    main.queue_free()
    await get_tree().process_frame

# --- fog of war ----------------------------------------------------------

func _test_fog_reveal_states() -> void:
    print("-- fog of war --")
    var fog = FogScript.new()
    add_child(fog)

    var scout = EXPLORER_SCENE.instantiate()
    scout.team = 0
    add_child(scout)
    scout.global_position = Vector3(-40, 0, 0)

    _assert(FogScript.GRID == 64 and is_equal_approx(FogScript.CELL_SIZE, 1.875), "fog grid is 64x64 over the 120 m map")
    _assert(is_equal_approx(FogScript.UPDATE_HZ, 5.0), "fog recomputes vision at 5 Hz")
    _assert(fog.get_node_or_null("FogOverlay") != null, "fog builds its world overlay")

    fog.update_vision([scout], [], 0)
    _assert(fog.is_visible_at(Vector3(-40, 0, 0)), "own unit reveals the cell it stands in")
    _assert(fog.is_visible_at(Vector3(-33, 0, 0)), "a cell 7 m away is inside the explorer's 18 m radius")
    _assert(not fog.is_explored_at(Vector3(20, 0, 0)), "a far cell stays unexplored")

    scout.global_position = Vector3(40, 0, 0)
    fog.update_vision([scout], [], 0)
    _assert(fog.is_explored_at(Vector3(-40, 0, 0)) and not fog.is_visible_at(Vector3(-40, 0, 0)), "explored cells are remembered after the unit leaves")

    # Free immediately: a queued-free scout would still be in the "unit" group
    # while the next test builds its main scene.
    scout.free()
    fog.free()

func _test_fog_hides_enemies() -> void:
    print("-- fog hides enemies --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    main.fog.force_update()

    var enemy = main.get_node_or_null("World/EnemyTank")
    _assert(enemy != null and not enemy.visible, "enemy outside vision is hidden")
    _assert(not main.enemy_forge.visible, "enemy forge outside vision is hidden")
    _assert(main.player_forge.visible, "own structures are never hidden")

    if enemy != null:
        enemy.global_position = Vector3(-30, 0, 7)
        main.fog.force_update()
        _assert(enemy.visible, "enemy entering a visible cell becomes visible")

    main.queue_free()

# --- minimap --------------------------------------------------------------

func _test_minimap() -> void:
    print("-- minimap --")
    var main = MAIN_SCENE.instantiate()
    add_child(main)
    await get_tree().process_frame
    main.fog.force_update()

    var mini = main.minimap
    _assert(mini != null and is_equal_approx(mini.size.x, 220.0) and is_equal_approx(mini.size.y, 220.0), "minimap panel is 220x220")
    if mini == null:
        main.queue_free()
        return

    var texture: Texture2D = mini.sub_viewport.get_texture()
    _assert(texture != null and texture.get_width() == 220 and texture.get_height() == 220, "minimap render target is a non-empty 220x220 texture")
    _assert(mini.minimap_camera != null and mini.minimap_camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "minimap uses an orthographic top-down camera")

    mini.refresh_now()
    var kinds: Array = mini.blip_kinds()
    _assert(mini.blip_count() > 0 and kinds.has("vein") and kinds.has("forge") and kinds.has("structure") and kinds.has("unit"), "minimap draws veins, forges, structures and units")

    var build_bar = main.get_node_or_null("HUD/Root/BuildBar")
    _assert(build_bar != null and mini.position.y + mini.size.y <= build_bar.position.y, "minimap sits above the build catalogue")

    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = Vector2(165, 110)
    mini._gui_input(click)
    _assert(absf(main.camera.focus.x - 30.0) < 0.6 and absf(main.camera.focus.z) < 0.6, "minimap click moves the camera focus to that world point")

    main.queue_free()

# --- navigation / separation ---------------------------------------------

# Adds a navigation region and waits until the server has synced this region's
# own polygons. Counting physics frames is not enough: the sync runs on the
# server's schedule, and on the World3D's shared navigation map it can land a
# frame later, which made the "baked path" case fail only in some test orders.
func _add_navigation(nav: Node) -> void:
    add_child(nav)
    var guard := 0
    while NavigationServer3D.region_get_iteration_id(nav.get_rid()) == 0 and guard < 120:
        await get_tree().physics_frame
        guard += 1
    _assert(NavigationServer3D.region_get_iteration_id(nav.get_rid()) > 0, "the navigation region syncs to the map")

func _test_navigation_bake() -> void:
    print("-- navigation bake --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    _assert(nav is NavigationRegion3D, "navigation node is a NavigationRegion3D")
    _assert(nav.baked and nav.polygon_count > 0, "navmesh bakes polygons at runtime")
    _assert(nav.is_map_ready(), "navigation map synchronizes")

    var inside: Vector3 = nav.clamp_point(Vector3.ZERO)
    _assert(Vector2(inside.x, inside.z).length() >= NavigationScript.HOLE_RADIUS, "a destination inside the pit clamps outside the hole")
    var outside: Vector3 = nav.clamp_point(Vector3(400, 0, -400))
    _assert(absf(outside.x) <= NavigationScript.MAP_HALF and absf(outside.z) <= NavigationScript.MAP_HALF, "an off-map destination clamps inside the map")

    var path: PackedVector3Array = NavigationServer3D.map_get_path(nav.get_navigation_map(), Vector3(-34, 0, 7), Vector3(34, 0, 7), true)
    _assert(path.size() > 2, "the baked path around the pit has intermediate points")
    var min_radius := 999.0
    for p in path:
        min_radius = minf(min_radius, Vector2(p.x, p.z).length())
    _assert(min_radius > NavigationScript.PIT_RADIUS, "every baked path point stays outside the pit")

    nav.free()
    await get_tree().process_frame

func _test_unit_paths_around_pit() -> void:
    print("-- unit crosses the pit --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var unit = EXPLORER_SCENE.instantiate()
    add_child(unit)
    unit.global_position = Vector3(-34, 0, 7)
    await get_tree().physics_frame

    unit.move_to(Vector3(34, 0, 7))
    await get_tree().physics_frame
    await get_tree().physics_frame
    await get_tree().physics_frame
    _assert(unit.path_updates > 0, "the move order hands the destination to the navigation agent")

    var min_radius := 999.0
    var steps := 0
    while steps < 1200 and unit.has_move_target:
        unit._physics_process(1.0 / 60.0)
        min_radius = minf(min_radius, Vector2(unit.global_position.x, unit.global_position.z).length())
        steps += 1

    _assert(steps < 1200, "unit reaches the far side of the pit")
    _assert(min_radius > NavigationScript.PIT_RADIUS, "unit never enters the pit hole (min radius %.2f m)" % min_radius)
    _assert(unit.global_position.distance_to(Vector3(34, 0, 7)) < 1.5, "unit ends at the ordered destination")

    if is_instance_valid(unit):
        unit.free()
    nav.free()
    await get_tree().process_frame

func _test_separation_same_destination() -> void:
    print("-- separation --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var first = EXPLORER_SCENE.instantiate()
    var second = EXPLORER_SCENE.instantiate()
    add_child(first)
    add_child(second)
    first.global_position = Vector3(-10, 0, 30)
    second.global_position = Vector3(-9.4, 0, 30)
    await get_tree().physics_frame

    var shared := Vector3(5, 0, 30)
    first.move_to(shared)
    second.move_to(shared)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var steps := 0
    var max_idle_jump := 0.0
    var settled := false
    while steps < 1200:
        steps += 1
        first._physics_process(1.0 / 60.0)
        second._physics_process(1.0 / 60.0)
        if not first.has_move_target and not second.has_move_target:
            settled = true
            break
    _assert(settled, "both units finish the move order")

    # Once both are idle, only separation moves them: it must be a small step,
    # never a snap.
    for i in range(40):
        var before: Vector3 = first.global_position
        first._physics_process(1.0 / 60.0)
        second._physics_process(1.0 / 60.0)
        max_idle_jump = maxf(max_idle_jump, first.global_position.distance_to(before))

    var gap: float = Vector2(first.global_position.x - second.global_position.x, first.global_position.z - second.global_position.z).length()
    _assert(gap > 1.0, "two units ordered to one point end more than 1 m apart (gap %.2f m)" % gap)
    _assert(max_idle_jump <= first.speed * (1.0 / 60.0) * first.SEPARATION_STEP_FRACTION + 0.01, "separation pushes smoothly without teleporting")

    if is_instance_valid(first):
        first.free()
    if is_instance_valid(second):
        second.free()
    nav.free()
    await get_tree().process_frame

func _test_group_spread_destinations() -> void:
    print("-- group spread --")
    var center := Vector3(5, 0, -24)
    # E9: the disc grows with the group at contact spacing (r = 0,8 m explorers),
    # so six units no longer fit the old fixed 1.5 m disc. The bound is computed.
    var disc: float = SelectionScript.group_spread_radius(6, 0.8)
    var points: Array = SelectionScript.spread_destinations(center, 6, 0.8)
    _assert(points.size() == 6, "six slots are generated for six units")
    var distinct := {}
    var max_offset := 0.0
    for point in points:
        distinct[Vector2(snappedf(point.x, 0.001), snappedf(point.z, 0.001))] = true
        max_offset = maxf(max_offset, Vector2(point.x - center.x, point.z - center.z).length())
    _assert(distinct.size() == 6, "the six destinations are all distinct")
    _assert(max_offset <= disc + 0.001, "every destination stays inside the group disc (%.2f m)" % disc)
    var closest := 999.0
    for i in range(points.size()):
        for j in range(i + 1, points.size()):
            closest = minf(closest, Vector2(points[i].x - points[j].x, points[i].z - points[j].z).length())
    _assert(closest >= 0.85 * (0.8 + 0.8), "destinations keep 0,85 × (r1 + r2) apart (closest %.2f m)" % closest)

    # End to end: six real units under one order get six distinct targets.
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame
    var selector = SelectionScript.new()
    add_child(selector)
    var units: Array = []
    for i in range(6):
        var unit = EXPLORER_SCENE.instantiate()
        add_child(unit)
        unit.global_position = Vector3(-18 + i * 2.5, 0, -24)
        units.append(unit)
    await get_tree().physics_frame
    selector.select_units(units)
    var moved: int = selector.order_move(center)
    _assert(moved == 6, "the group order reaches all six units")
    var targets := {}
    for unit in units:
        targets[Vector2(snappedf(unit.move_target.x, 0.001), snappedf(unit.move_target.z, 0.001))] = true
    _assert(targets.size() == 6, "six units receive six distinct destinations")

    for unit in units:
        if is_instance_valid(unit):
            unit.free()
    selector.free()
    nav.free()
    await get_tree().process_frame

func _test_repath_on_new_destination() -> void:
    print("-- re-path --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var unit = EXPLORER_SCENE.instantiate()
    add_child(unit)
    unit.global_position = Vector3(-30, 0, -20)
    await get_tree().physics_frame

    unit.move_to(Vector3(-30, 0, 20))
    await get_tree().physics_frame
    await get_tree().physics_frame
    var after_order: int = unit.path_updates
    for i in range(60):
        unit._physics_process(1.0 / 60.0)
    _assert(unit.path_updates == after_order, "the path is not recalculated while the destination is unchanged")

    var before: Vector3 = unit.global_position
    unit.move_to(Vector3(10, 0, 20))
    _assert(unit.path_updates > after_order, "a new destination requests a new path")
    await get_tree().physics_frame
    await get_tree().physics_frame
    var distance_before: float = unit._flat_distance(Vector3(10, 0, 20))
    for i in range(60):
        unit._physics_process(1.0 / 60.0)
    _assert(unit._flat_distance(Vector3(10, 0, 20)) < distance_before, "the unit follows the recalculated path")
    _assert(unit.global_position.distance_to(before) > 0.5, "the unit moved after the new order")

    if is_instance_valid(unit):
        unit.free()
    nav.free()
    await get_tree().process_frame

# --- E9 collision: minimum distance between units -------------------------

# Minimum distance the criteria measure: 0,85 × (r1 + r2), with r from each unit.
const E9_CONTACT_FACTOR := 0.85
const E9_TRANSIENT_FRAMES := 30  # 0,5 s at 60 tps

func _pair_min_distance(a: Node3D, b: Node3D) -> float:
    return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()

# Number of pairs closer than 0,85 × (r1 + r2) (with a 1 cm tolerance).
func _pair_violations(units: Array) -> int:
    var count := 0
    for i in range(units.size()):
        var a = units[i]
        if not is_instance_valid(a):
            continue
        for j in range(i + 1, units.size()):
            var b = units[j]
            if not is_instance_valid(b):
                continue
            var limit: float = E9_CONTACT_FACTOR * (a.contact_radius() + b.contact_radius())
            if _pair_min_distance(a, b) < limit - 0.01:
                count += 1
    return count

# Advances the run length of every pair that is currently too close. A pair's
# transient is its own continuous run of frames, not the whole group's.
func _advance_pair_runs(units: Array, runs: Dictionary) -> Dictionary:
    var next := {}
    for i in range(units.size()):
        var a = units[i]
        if not is_instance_valid(a):
            continue
        for j in range(i + 1, units.size()):
            var b = units[j]
            if not is_instance_valid(b):
                continue
            var limit: float = E9_CONTACT_FACTOR * (a.contact_radius() + b.contact_radius())
            if _pair_min_distance(a, b) < limit - 0.01:
                var key := i * 100000 + j
                next[key] = int(runs.get(key, 0)) + 1
    return next

func _longest_run(runs: Dictionary) -> int:
    var longest := 0
    for key in runs:
        longest = maxi(longest, int(runs[key]))
    return longest

func _spawn_test_explorers(positions: Array, p_team: int = 0) -> Array:
    var units: Array = []
    for pos in positions:
        var unit = EXPLORER_SCENE.instantiate()
        unit.team = p_team
        add_child(unit)
        unit.global_position = pos
        units.append(unit)
    return units

func _free_all(units: Array) -> void:
    for unit in units:
        if is_instance_valid(unit):
            unit.free()

func _test_collision_hundred_at_one_point() -> void:
    print("-- collision: 100 units ordered to one point --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var positions: Array = []
    for i in range(100):
        positions.append(Vector3(-30.0 + float(i % 10) * 2.0, 0, 30.0 + float(i / 10) * 2.0))
    var units := _spawn_test_explorers(positions)
    await get_tree().physics_frame

    # The player's order: all 100 selected, one click. order_move spreads the
    # destinations over the group disc, as the right click does.
    var point := Vector3(0, 0, 40)
    var selector = SelectionScript.new()
    add_child(selector)
    selector.select_units(units)
    var ordered: int = selector.order_move(point)
    _assert(ordered == 100, "the order reaches all 100 selected units (%d)" % ordered)

    var runs := {}
    var worst_run := 0
    for frame in range(300):  # 5 s
        await get_tree().physics_frame
        runs = _advance_pair_runs(units, runs)
        worst_run = maxi(worst_run, _longest_run(runs))

    var final_violations := _pair_violations(units)
    _assert(final_violations == 0, "100 units ordered to one point: no pair closer than 0,85 × (r1 + r2) after 5 s (%d pairs)" % final_violations)
    _assert(worst_run <= E9_TRANSIENT_FRAMES, "100 units ordered to one point: no pair stays too close over 0,5 s (worst pair run %d frames)" % worst_run)
    var farthest := 0.0
    for unit in units:
        farthest = maxf(farthest, Vector2(unit.global_position.x - point.x, unit.global_position.z - point.z).length())
    _assert(farthest < 15.0, "100 units ordered to one point stay grouped around the point (farthest %.2f m)" % farthest)

    _free_all(units)
    selector.free()
    nav.free()
    await get_tree().process_frame

# Informative only, no hard assertion: every unit sent to the exact same point
# with move_to, which the player's order never does. Its numbers are reported.
func _test_stress_same_exact_point() -> void:
    print("-- stress: same exact point (informative, no assertion) --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var positions: Array = []
    for i in range(100):
        positions.append(Vector3(-30.0 + float(i % 10) * 2.0, 0, 30.0 + float(i / 10) * 2.0))
    var units := _spawn_test_explorers(positions)
    await get_tree().physics_frame

    var point := Vector3(0, 0, 40)
    for unit in units:
        unit.move_to(point)

    var runs := {}
    var worst_run := 0
    for frame in range(300):  # 5 s
        await get_tree().physics_frame
        runs = _advance_pair_runs(units, runs)
        worst_run = maxi(worst_run, _longest_run(runs))
    var farthest := 0.0
    for unit in units:
        farthest = maxf(farthest, Vector2(unit.global_position.x - point.x, unit.global_position.z - point.z).length())
    print("STRESS same-exact-point: pairs too close at 5 s = %d, worst pair run = %d frames, farthest = %.2f m" % [_pair_violations(units), worst_run, farthest])

    _free_all(units)
    nav.free()
    await get_tree().process_frame

func _test_collision_crossing_groups() -> void:
    print("-- collision: two groups crossing --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    # Group A runs west to east along z = 35; group B runs south to north along
    # x = 0. Both lanes cross at (0, 0, 35), well outside the pit (r 13.5 m).
    var a_start: Array = []
    var a_goal: Array = []
    var b_start: Array = []
    var b_goal: Array = []
    for i in range(20):
        var col := float(i % 5 - 2) * 2.0
        var row := float(i / 5 - 2) * 2.0
        a_start.append(Vector3(-25.0 + col, 0, 35.0 + row))
        a_goal.append(Vector3(25.0 + col, 0, 35.0 + row))
        b_start.append(Vector3(col, 0, 25.0 + row))
        b_goal.append(Vector3(col, 0, 45.0 + row))
    var group_a := _spawn_test_explorers(a_start)
    var group_b := _spawn_test_explorers(b_start)
    var everyone := group_a + group_b
    await get_tree().physics_frame
    # Each group gets one player order (order_move spreads its destinations).
    var selector = SelectionScript.new()
    add_child(selector)
    selector.select_units(group_a)
    selector.order_move(Vector3(25, 0, 35))
    selector.select_units(group_b)
    selector.order_move(Vector3(0, 0, 45))

    var runs := {}
    var worst_run := 0
    var frames := 0
    while frames < 900:  # 15 s budget
        await get_tree().physics_frame
        frames += 1
        runs = _advance_pair_runs(everyone, runs)
        worst_run = maxi(worst_run, _longest_run(runs))
        var arrived := true
        for unit in everyone:
            if unit.has_move_target:
                arrived = false
                break
        if arrived:
            break

    var arrived_count := 0
    for unit in everyone:
        if unit.global_position.distance_to(unit.move_target) < 1.5:
            arrived_count += 1
    _assert(arrived_count == 40, "crossing groups: all 40 units reach their goals and go around each other (%d/40)" % arrived_count)
    _assert(_pair_violations(everyone) == 0, "crossing groups: no pair closer than 0,85 × (r1 + r2) at the end")
    _assert(worst_run <= E9_TRANSIENT_FRAMES, "crossing groups: no pair stays too close over 0,5 s (worst pair run %d frames)" % worst_run)

    _free_all(everyone)
    selector.free()
    nav.free()
    await get_tree().process_frame

func _test_attacker_keeps_range() -> void:
    print("-- collision: attacker keeps its range --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var attacker = EXPLORER_SCENE.instantiate()
    var enemy = EXPLORER_SCENE.instantiate()
    enemy.team = 1
    add_child(attacker)
    add_child(enemy)
    attacker.global_position = Vector3(-30, 0, 40)
    enemy.global_position = Vector3(-30, 0, 41.5)
    await get_tree().physics_frame
    # A friendly unit walks through both of them.
    var pusher = _spawn_test_explorers([Vector3(-30, 0, 36)])[0]
    await get_tree().physics_frame
    pusher.move_to(Vector3(-30, 0, 44))

    var start: Vector3 = attacker.global_position
    for frame in range(90):
        await get_tree().physics_frame
    var in_range: bool = attacker.global_position.distance_to(enemy.global_position) <= attacker.attack_range
    _assert(attacker.global_position.distance_to(start) < 0.01, "an attacking unit is not pushed out of its range (moved %.3f m)" % attacker.global_position.distance_to(start))
    _assert(in_range, "the attacker still reaches its target after the push")
    _assert(enemy.current_health < enemy.max_health, "the attacker keeps firing from its range")

    _free_all([attacker, enemy, pusher])
    nav.free()
    await get_tree().process_frame

func _test_resting_units_yield() -> void:
    print("-- collision: resting units yield to moving ones --")
    var nav = NavigationScript.new()
    await _add_navigation(nav)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var resting = _spawn_test_explorers([Vector3(-25, 0, 40)])[0]
    var mover = _spawn_test_explorers([Vector3(-30, 0, 40)])[0]
    await get_tree().physics_frame

    # Free run of the same 10 m with nobody in the way: the reference time.
    var free = _spawn_test_explorers([Vector3(-30, 0, 20)])[0]
    await get_tree().physics_frame
    free.move_to(Vector3(-20, 0, 20))
    var free_frames := 0
    while free_frames < 240 and free.has_move_target:
        await get_tree().physics_frame
        free_frames += 1
    _free_all([free])

    mover.move_to(Vector3(-20, 0, 40))
    var frames := 0
    while frames < 240 and mover.has_move_target:
        await get_tree().physics_frame
        frames += 1
    var shove: float = resting.global_position.distance_to(Vector3(-25, 0, 40))
    _assert(shove >= 0.3, "the resting unit yields to the mover (moved %.2f m)" % shove)
    _assert(frames <= free_frames + 10, "the moving unit is not slowed by a resting one (%d frames, free run %d)" % [frames, free_frames])
    _assert(mover.global_position.distance_to(Vector3(-20, 0, 40)) < 1.5, "the moving unit reaches its goal past the resting one")

    _free_all([resting, mover])
    nav.free()
    await get_tree().process_frame

# --- E7 shell: menus, pause and settings --------------------------------

func _test_menu_before_world() -> void:
    print("-- e7 menu before world --")
    var app = APP_SCENE.instantiate()
    add_child(app)
    _assert(app.screen_name() == "intro", "shell boots into the intro")
    _assert(app.intro_screen.visible and app.intro_button != null, "intro offers a click-to-start target")
    app.dismiss_intro()
    _assert(app.screen_name() == "menu", "dismissing the intro opens the main menu")
    _assert(app.menu_screen.visible and not app.intro_screen.visible, "the main menu is the visible screen")
    _assert(app.main == null and app.get_node_or_null("Main") == null, "no world exists while in the menu")
    _assert(app.start_button != null and app.start_button.text == "EMPEZAR", "menu offers EMPEZAR")
    _assert(app.quit_button != null, "menu offers SALIR")
    _assert(app.quit_button.disabled == OS.has_feature("editor"), "SALIR is disabled only when running from the editor")
    app.queue_free()

func _test_start_builds_world() -> void:
    print("-- e7 start --")
    var app = APP_SCENE.instantiate()
    add_child(app)
    app.dismiss_intro()
    app.start_game()
    _assert(app.main != null and app.get_node_or_null("Main") == app.main, "EMPEZAR instantiates the world")
    _assert(app.main.get_node_or_null("World") != null, "the world node is built on Start")
    _assert(app.main.player_forge != null and app.main.enemy_forge != null, "both forges exist in the generated world")
    _assert(not app.menu_screen.visible, "the menu hides when the game starts")
    _assert(not get_tree().paused, "starting the game leaves the tree running")
    _assert(app.main.is_hud_visible(), "the gameplay HUD is visible during play")
    app.queue_free()
    await get_tree().process_frame

func _test_esc_pause_and_resume() -> void:
    print("-- e7 pause --")
    var app = APP_SCENE.instantiate()
    add_child(app)
    app.dismiss_intro()
    app.start_game()
    var main = app.main
    main._sync_drill_audio()
    var audio = _audio()
    _assert(audio.current_loop == "drill_loop", "the drill loop runs before pause")

    var esc := InputEventKey.new()
    esc.pressed = true
    esc.keycode = KEY_ESCAPE
    main._unhandled_input(esc)
    _assert(main.paused and get_tree().paused, "Esc pauses the game and freezes the tree")
    _assert(not main.can_process(), "the world stops processing while paused")
    _assert(not main.is_hud_visible(), "the gameplay HUD hides behind the pause menu")
    var pause_menu = main.get_node_or_null("PauseMenu")
    _assert(pause_menu != null, "pause shows its own layer")
    _assert(pause_menu != null and pause_menu.can_process(), "the pause layer keeps processing while frozen")
    _assert(audio.is_music_ducked(), "pause ducks the music bed")
    _assert(audio.current_loop == "", "pause stops the extraction loop")

    pause_menu.open_settings()
    _assert(pause_menu.settings_panel.visible, "pause can open settings")
    pause_menu.handle_escape()
    _assert(not pause_menu.settings_panel.visible, "Esc in settings returns to the pause list")
    _assert(get_tree().paused and main.paused, "backing out of settings keeps the game paused")

    pause_menu.handle_escape()
    _assert(not get_tree().paused and not main.paused, "Esc on the pause list resumes the game")
    _assert(main.is_hud_visible(), "the HUD returns on resume")
    _assert(main.get_node_or_null("PauseMenu") == null, "resume removes the pause layer")
    app.queue_free()
    await get_tree().process_frame

func _test_settings_apply_and_persist() -> void:
    print("-- e7 settings --")
    var audio = _audio()
    if audio == null:
        _assert(false, "audio manager available for settings")
        return
    audio.clear_duck()
    var panel = SettingsPanelScript.new()
    add_child(panel)
    await get_tree().process_frame

    var music_index := AudioServer.get_bus_index("Music")
    panel.set_slider_value("Music", 35)
    _assert(absf(audio.music_percent - 35.0) < 0.01, "the music slider changes the Music bus level")
    var expected := AudioManagerScript.MUSIC_DB + linear_to_db(0.35)
    _assert(absf(AudioServer.get_bus_volume_db(music_index) - expected) < 0.05, "the Music bus follows the slider in dB")

    var config := ConfigFile.new()
    _assert(config.load(AudioManagerScript.SETTINGS_PATH) == OK, "settings.cfg is written to user://")
    _assert(int(config.get_value("audio", "music", -1)) == 35, "the music level is persisted")
    _assert(int(config.get_value("audio", "master", -1)) == audio.master_percent(), "the master level is persisted")

    audio.set_bus_percent("Music", 100)
    _assert(audio.load_settings(), "settings reload from disk")
    _assert(absf(audio.music_percent - 35.0) < 0.01, "a reload restores the persisted music level")

    panel.set_slider_value("Master", 70)
    audio.set_muted(true)
    audio.set_muted(false)
    _assert(audio.master_level == 7 and not audio.muted, "mute remembers the previous master volume")

    panel.set_slider_value("Music", 100)
    panel.set_slider_value("Master", 100)
    _assert(audio.master_level == 10 and not audio.muted, "the mixer returns to full volume")
    audio.save_settings()
    panel.queue_free()
    await get_tree().process_frame

func _test_restart_clean_game() -> void:
    print("-- e7 restart --")
    var app = APP_SCENE.instantiate()
    add_child(app)
    app.dismiss_intro()
    app.start_game()
    var first = app.main
    first.economy.ore = 7
    first.build_manager.place_structure_checked(StructureScript.Type.SOLAR, Vector3(12, 0, 12), 0)
    app.restart_game()
    _assert(app.main != null and app.main != first, "restart replaces the world")
    _assert(first.get_parent() == null, "the old world leaves the tree")
    _assert(app.main.economy.ore == 300, "restart gives a clean economy")
    _assert(app.main.build_manager.structures.size() > 0, "restart rebuilds the starting base")
    _assert(not app.main._game_over and not get_tree().paused, "restart starts a live game")
    _assert(app.main.get_node_or_null("GameOver") == null, "restart clears any end screen")
    app.queue_free()
    await get_tree().process_frame

func _test_end_screen_retry_and_menu() -> void:
    print("-- e7 end screen --")
    var app = APP_SCENE.instantiate()
    add_child(app)
    app.dismiss_intro()
    app.start_game()
    var main = app.main
    main.enemy_forge.take_damage(5000)
    var result = main.get_node_or_null("GameOver/ResultLabel")
    _assert(result != null and "VICTORIA" in result.text, "victory screen names the result")
    var cause = main.get_node_or_null("GameOver/CauseLabel")
    _assert(cause != null and "Forja enemiga" in cause.text, "victory screen states the cause")
    _assert(main.get_node_or_null("GameOver/Buttons/RetryButton") != null, "end screen offers REINTENTAR")
    _assert(main.get_node_or_null("GameOver/Buttons/MenuButton") != null, "end screen offers MENU PRINCIPAL")
    _assert(not main.is_hud_visible(), "the gameplay HUD hides behind the end screen")
    _assert(get_tree().paused, "the end screen freezes the world")

    main.get_node("GameOver/Buttons/RetryButton").pressed.emit()
    _assert(app.main != null and app.main != main, "REINTENTAR asks the shell for a fresh game")
    _assert(app.main.economy.ore == 300 and not get_tree().paused, "retry starts from the initial state")

    app.main.player_forge.take_damage(5000)
    var second = app.main
    var defeat = second.get_node_or_null("GameOver/ResultLabel")
    _assert(defeat != null and "DERROTA" in defeat.text, "losing your Forge shows the defeat screen")
    second.get_node("GameOver/Buttons/MenuButton").pressed.emit()
    _assert(app.main == null, "MENU PRINCIPAL drops the world")
    _assert(app.screen_name() == "menu" and not get_tree().paused, "returning to the menu unpauses the shell")
    app.queue_free()
    await get_tree().process_frame

# --- helpers -------------------------------------------------------------

func _assert(condition: bool, msg: String) -> void:
    if condition:
        _passes += 1
        print("PASS: %s" % msg)
    else:
        _failures += 1
        print("FAIL: %s" % msg)
        push_error("FAIL: %s" % msg)
