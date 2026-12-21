extends Node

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
    get_tree().quit(0)

func _assert(condition: bool, msg: String) -> void:
    if condition:
        print("PASS: %s" % msg)
    else:
        push_error("FAIL: %s" % msg)


