extends Node3D
var Structure = preload("res://scripts/structure.gd")

# Main scene script for VETA E3 slice (combat, AI, win/lose)

func _ready():
    # Initialize core systems
    var economy = preload("res://scripts/economy.gd").new()
    add_child(economy)

    var build_manager = preload("res://scripts/build_manager.gd").new()
    build_manager.name = "BuildManager"
    build_manager.economy = economy
    add_child(build_manager)

    # Create player Forge (network provider and win/lose anchor)
    var player_forge = preload("res://scripts/forge.gd").new()
    player_forge.name = "PlayerForge"
    player_forge.position = Vector3(-30, 0, 0)
    player_forge.team = 0
    add_child(player_forge)

    # Create enemy Forge
    var enemy_forge = preload("res://scripts/forge.gd").new()
    enemy_forge.name = "EnemyForge"
    enemy_forge.position = Vector3(30, 0, 0)
    enemy_forge.team = 1
    add_child(enemy_forge)

    # Connect forge death signals to game_over handler
    player_forge.connect("died", Callable(self, "_on_forge_died"))
    enemy_forge.connect("died", Callable(self, "_on_forge_died"))

    # For demonstration, place a few ore veins and starting drills linked to the forges
    var ore_vein = preload("res://scripts/ore_vein.gd").new()
    ore_vein.reserve = 500
    ore_vein.position = Vector3(0,0,0)
    add_child(ore_vein)

    # Player side drill (within forge network)
    build_manager.place_structure(Structure.Type.DRILL, player_forge.position + Vector3(5,0,0), ore_vein)
    # Enemy side drill (within enemy forge network)
    build_manager.place_structure(Structure.Type.DRILL, enemy_forge.position + Vector3(-5,0,0), ore_vein)

    # Place a relay near each forge for network (optional, forge already provides network)
    build_manager.place_structure(Structure.Type.RELAY, player_forge.position + Vector3(10,0,0))
    build_manager.place_structure(Structure.Type.RELAY, enemy_forge.position + Vector3(-10,0,0))

    # Spawn initial player units (4 Units)
    var unit_scene = preload("res://units/explorer.tscn")
    for i in range(4):
        var unit = unit_scene.instantiate()
        unit.team = 0
        unit.position = player_forge.position + Vector3(i*2,0,0)
        unit.name = "PlayerUnit_%d" % i
        add_child(unit)

    # Spawn initial enemy units (2 Units)
    var enemy_unit_scene = preload("res://units/tank.tscn")
    for i in range(2):
        var unit = enemy_unit_scene.instantiate()
        unit.team = 1
        unit.position = enemy_forge.position + Vector3(i*2,0,0)
        unit.name = "EnemyUnit_%d" % i
        add_child(unit)

    # Add EnemyAI node and configure
    var enemy_ai = preload("res://scripts/enemy_ai.gd").new()
    enemy_ai.wave_interval = 45.0
    enemy_ai.target_forge = player_forge
    # Create a dummy spawn point node under Main for enemy AI
    var spawn_node = Node3D.new()
    spawn_node.name = "EnemySpawn"
    spawn_node.position = enemy_forge.position + Vector3(-15,0,0)
    add_child(spawn_node)
    enemy_ai.spawn_point = spawn_node
    add_child(enemy_ai)

    # Add HUD placeholder (simple text display)
    var hud_label = Label.new()
    hud_label.name = "HUD"
    hud_label.text = "VETA E3 Slice – Combat & AI"
    add_child(hud_label)

    print("VETA E3 slice combat/AI initialized")

func _process(delta):
    # Tick economy and structures each frame
    var manager = get_node_or_null("BuildManager")
    if manager:
        manager.tick(delta)

func _on_forge_died(team):
    # The opposite team wins when a forge is destroyed
    var winner = 1 - team
    var cause = "Forge destroyed"
    game_over(winner, cause)

func game_over(winner: int, cause: String) -> void:
    var result_text = ("VICTORIA" if winner == 0 else "DERROTA") + " - " + cause
    var result_label = Label.new()
    result_label.text = result_text
    result_label.name = "ResultLabel"
    result_label.anchor_left = 0.5
    result_label.anchor_top = 0.5
    result_label.set_position(Vector2(-100, -20))
    add_child(result_label)
    get_tree().paused = true
    print("PASS: game_over triggered winner=%d cause=%s" % [winner, cause])

