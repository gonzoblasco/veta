extends Node

class_name EnemyAI

# Enemy wave director: every wave_interval seconds it pushes a squad of tanks
# towards the player Forge. The @export default is 45 s, but the slice sets 90 s
# in main.gd (_setup_enemy_ai), and the wave test shortens it to 3 s.
@export var wave_interval: float = 45.0
@export var units_per_wave: int = 3
@export var unit_scene_path: String = "res://units/tank.tscn"
@export var team: int = 1
@export var enabled: bool = true

var time_since_last_wave: float = 0.0
# Emitted once per dispatched wave; the audio layer raises the alarm and ducks
# the music from this signal.
signal wave_spawned(wave_index: int)
var spawn_point: Node3D = null
var target_forge: Node3D = null
var spawn_parent: Node = null
var waves_spawned: int = 0

func _ready():
    if not spawn_point:
        spawn_point = get_node_or_null("EnemySpawn")

func _process(delta):
    if not enabled:
        return
    if target_forge == null or not is_instance_valid(target_forge):
        return
    time_since_last_wave += delta
    if time_since_last_wave >= wave_interval:
        time_since_last_wave = 0.0
        spawn_wave()

func time_to_next_wave() -> float:
    return maxf(wave_interval - time_since_last_wave, 0.0)

func spawn_wave() -> Array:
    var spawned: Array = []
    if spawn_point == null or not is_instance_valid(spawn_point):
        push_error("EnemyAI: missing spawn point")
        return spawned
    if target_forge == null or not is_instance_valid(target_forge):
        push_error("EnemyAI: missing target forge")
        return spawned
    # load() instead of preload(): the scene path is configurable per instance.
    var unit_scene = load(unit_scene_path)
    if unit_scene == null:
        push_error("EnemyAI: cannot load %s" % unit_scene_path)
        return spawned
    var parent: Node = spawn_parent
    if parent == null or not is_instance_valid(parent):
        parent = get_parent()
    if parent == null:
        parent = get_tree().current_scene
    if parent == null:
        push_error("EnemyAI: no parent to receive spawned units")
        return spawned

    for i in range(units_per_wave):
        var unit = unit_scene.instantiate()
        unit.team = team
        unit.attack_target = target_forge
        parent.add_child(unit)
        unit.global_position = spawn_point.global_position + Vector3(i * 2.0, 0.0, 0.0)
        spawned.append(unit)
    waves_spawned += 1
    print("EnemyAI: wave %d spawned (%d units) at %s" % [waves_spawned, spawned.size(), str(spawn_point.global_position)])
    wave_spawned.emit(waves_spawned)
    return spawned
