extends Node

# Headless test suite for the VETA E3 slice.
# Run: godot --headless --path . --scene res://tests/run_tests.tscn --quit-after 5
# Exit code is 0 only when every case passes.

const EconomyScript = preload("res://scripts/economy.gd")
const BuildManagerScript = preload("res://scripts/build_manager.gd")
const StructureScript = preload("res://scripts/structure.gd")
const OreVeinScript = preload("res://scripts/ore_vein.gd")
const ForgeScript = preload("res://scripts/forge.gd")
const EnemyAIScript = preload("res://scripts/enemy_ai.gd")
const TANK_SCENE = preload("res://units/tank.tscn")
const EXPLORER_SCENE = preload("res://units/explorer.tscn")
const MAIN_SCENE = preload("res://scenes/main.tscn")

var _passes: int = 0
var _failures: int = 0
var _last_died_unit = null

func _ready() -> void:
    print("=== VETA E3 test suite ===")
    _test_economy()
    _test_combat_damage_and_death()
    _test_forge_destruction_game_over()
    _test_enemy_forge_destruction_victory()
    _test_enemy_wave()
    _test_unit_movement()
    print("=== SUMMARY: %d passed, %d failed ===" % [_passes, _failures])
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
    var placed = manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), vein)
    _assert(placed, "drill placement succeeded")
    _assert(economy.ore == 250, "drill cost deducted")

    var placed_relay = manager.place_structure(StructureScript.Type.RELAY, Vector3(5, 0, 0))
    _assert(placed_relay, "relay placement succeeded")

    manager.tick(1.0)
    _assert(economy.ore == 260, "ore after first tick")
    _assert(economy.energy == 195, "energy after first tick")

    var vein2 = OreVeinScript.new()
    vein2.reserve = 100
    vein2.extraction_rate = 10.0
    var placed2 = manager.place_structure(StructureScript.Type.DRILL, Vector3(500, 0, 0), vein2)
    _assert(placed2, "second drill placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 225, "ore after out-of-network drill tick")
    _assert(economy.energy == 185, "energy after out-of-network drill tick")

    var placed_refinery = manager.place_structure(StructureScript.Type.REFINERY, Vector3(2, 0, 0))
    _assert(placed_refinery, "refinery placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 165, "ore after refinery boost tick")
    _assert(economy.energy == 173, "energy after refinery boost tick")

    var placed_solar = manager.place_structure(StructureScript.Type.SOLAR, Vector3(0, 0, 5))
    _assert(placed_solar, "solar placement succeeded")
    manager.tick(1.0)
    _assert(economy.ore == 165, "ore after solar tick")
    _assert(economy.energy == 176, "energy after solar tick")

    var small_vein = OreVeinScript.new()
    small_vein.reserve = 5
    small_vein.extraction_rate = 10.0
    var placed_small = manager.place_structure(StructureScript.Type.DRILL, Vector3(0, 0, 0), small_vein)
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

# --- helpers -------------------------------------------------------------

func _assert(condition: bool, msg: String) -> void:
    if condition:
        _passes += 1
        print("PASS: %s" % msg)
    else:
        _failures += 1
        print("FAIL: %s" % msg)
        push_error("FAIL: %s" % msg)
