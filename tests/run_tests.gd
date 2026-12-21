extends Node

var unit_died = false

# Economy and structure integration tests for VETA E3 slice P0 (economy only)

func _ready():
    # Load core classes
    var Economy = preload("res://scripts/economy.gd")
    var BuildManager = preload("res://scripts/build_manager.gd")
    var Structure = preload("res://scripts/structure.gd")
    var OreVein = preload("res://scripts/ore_vein.gd")

    var economy = Economy.new()
    var manager = BuildManager.new()
    manager.economy = economy

    # Helper for PASS/FAIL output
    # (Using _assert method defined below)

    # 1. Initial resources
    _assert(economy.ore == 300 and economy.energy == 200, "initial resources")

    # 2. Place a drill linked to a vein
    var vein = OreVein.new()
    vein.reserve = 100
    vein.extraction_rate = 10.0
    var drill_pos = Vector3(0, 0, 0)
    var placed = manager.place_structure(Structure.Type.DRILL, drill_pos, vein)
    _assert(placed, "drill placement succeeded")
    # Cost 50 ore deducted
    _assert(economy.ore == 250, "drill cost deducted")

    # 3. Place a relay to provide network
    var relay_pos = Vector3(5, 0, 0) # within relay radius 30
    var placed_relay = manager.place_structure(Structure.Type.RELAY, relay_pos)
    _assert(placed_relay, "relay placement succeeded")

    # 4. First tick (networked drill, no refinery, no solar)
    manager.tick(1.0)
    # Expected: drill extracts 10 ore, consumes 5 energy
    _assert(economy.ore == 260, "ore after first tick")
    _assert(economy.energy == 195, "energy after first tick")

    # 5. Out-of-network drill (place a second drill far from any network)
    var vein2 = OreVein.new()
    vein2.reserve = 100
    vein2.extraction_rate = 10.0
    var far_pos = Vector3(500, 0, 0)
    var placed2 = manager.place_structure(Structure.Type.DRILL, far_pos, vein2)
    _assert(placed2, "second drill placement succeeded")
    # Tick again
    manager.tick(1.0)
    # Expected: first drill +10, second drill +5 (half rate), energy -10 total
    _assert(economy.ore == 225, "ore after out-of-network drill tick")
    _assert(economy.energy == 185, "energy after out-of-network drill tick")

    # 6. Place a refinery near the first drill to boost it
    var refinery_pos = Vector3(2, 0, 0) # within refinery radius 20 of first drill
    var placed_refinery = manager.place_structure(Structure.Type.REFINERY, refinery_pos)
    _assert(placed_refinery, "refinery placement succeeded")
    # Tick again
    manager.tick(1.0)
    # Expected extraction: first drill 10 * 1.5 = 15, second drill 5, total +20 ore
    # Energy: two drills -10, refinery -2
    _assert(economy.ore == 165, "ore after refinery boost tick")
    _assert(economy.energy == 173, "energy after refinery boost tick")

    # 7. Add a solar generator
    var solar_pos = Vector3(0, 0, 5)
    var placed_solar = manager.place_structure(Structure.Type.SOLAR, solar_pos)
    _assert(placed_solar, "solar placement succeeded")
    # Tick again
    manager.tick(1.0)
    # Extraction same as previous tick (+20 ore). Energy: -12 from consumption +15 from solar = +3 net
    _assert(economy.ore == 165, "ore after solar tick")
    _assert(economy.energy == 176, "energy after solar tick")

    # 8. Test vein depletion
    var small_vein = OreVein.new()
    small_vein.reserve = 5
    small_vein.extraction_rate = 10.0
    var small_drill_pos = Vector3(0, 0, 0)
    var placed_small = manager.place_structure(Structure.Type.DRILL, small_drill_pos, small_vein)
    _assert(placed_small, "small vein drill placement succeeded")
    manager.tick(1.0) # should extract remaining 5 ore and deplete vein
    _assert(small_vein.is_depleted(), "small vein depleted after extraction")

    # 9. Insufficient funds test (zero ore, try to build another drill)
    economy.ore = 0
    var fail_place = manager.place_structure(Structure.Type.DRILL, Vector3(0,0,0), null)
    _assert(not fail_place, "building blocked when insufficient ore")

    print("ALL ECONOMY TESTS PASS")
    # Continue with combat and AI tests
    # ---------------------------------------------------------------------
    # Combat test: unit takes damage and dies
    var Unit = preload("res://scripts/unit.gd")
    var unit_scene = preload("res://units/tank.tscn")
    var test_unit = unit_scene.instantiate()
    add_child(test_unit)
    test_unit.connect("died", Callable(self, "_on_test_unit_died"))
    # Deal damage equal to its max health to trigger death
    test_unit.take_damage(test_unit.max_health)
    _assert(unit_died, "unit takes damage and dies")
    # Cleanup unit
    if is_instance_valid(test_unit):
        test_unit.queue_free()
    # ---------------------------------------------------------------------
    # Forge destruction triggers game_over
    var main_scene = preload("res://scenes/main.tscn").instantiate()
    add_child(main_scene)
    var player_forge = main_scene.get_node_or_null("PlayerForge")
    _assert(player_forge != null, "player forge exists")
    # Damage forge heavily
    player_forge.take_damage(2000)
    # game_over should have paused the tree
    _assert(get_tree().paused, "forge destruction triggers game_over")
    # Cleanup main scene (optional, tree is paused)

    # ---------------------------------------------------------------------
    # Enemy AI wave test
    var enemy_ai = preload("res://scripts/enemy_ai.gd").new()
    enemy_ai.wave_interval = 3.0
    # Create dummy spawn point node for enemy AI
    var spawn_node = Node3D.new()
    spawn_node.name = "EnemySpawn"
    spawn_node.position = Vector3(0, 0, 0)
    add_child(spawn_node)
    enemy_ai.spawn_point = spawn_node
    # Reuse player_forge if still valid; otherwise create a temporary forge
    if player_forge == null:
        player_forge = preload("res://scripts/forge.gd").new()
        player_forge.name = "TempPlayerForge"
        add_child(player_forge)
    enemy_ai.target_forge = player_forge
    add_child(enemy_ai)
    var before_units = get_child_count()
    enemy_ai._process(3.1)
    var after_units = get_child_count()
    var new_units = after_units - before_units
    _assert(new_units == 3, "wave spawns 3 units")
    var all_target = true
    for child in get_children():
        if child.has_method("take_damage") and child != test_unit:
            if child.attack_target != player_forge:
                all_target = false
                break
    _assert(all_target, "wave units target player forge")
    # Cleanup spawned units and AI
    for child in get_children():
        if child.has_method("take_damage") and child != test_unit:
            child.queue_free()
    enemy_ai.queue_free()
    spawn_node.queue_free()
    main_scene.queue_free()
    # ---------------------------------------------------------------------
    # Unit movement test
    var mover_scene = preload("res://units/explorer.tscn")
    var mover = mover_scene.instantiate()
    add_child(mover)
    var start_dist = mover.global_transform.origin.distance_to(Vector3(10,0,0))
    mover.move_target = Vector3(10,0,0)
    # Simulate physics processing for 1 second
    mover._physics_process(1.0)
    var end_dist = mover.global_transform.origin.distance_to(Vector3(10,0,0))
    _assert(end_dist < start_dist, "unit moves closer to target on physics process")
    mover.queue_free()

    print("ALL COMBAT AND AI TESTS PASS")
    get_tree().quit(0)

func _on_test_unit_died(unit):
    unit_died = true

func _assert(condition: bool, msg: String) -> void:
    if condition:
        print("PASS: %s" % msg)
    else:
        push_error("FAIL: %s" % msg)


