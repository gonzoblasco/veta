extends Node

class_name EnemyAI

@export var wave_interval: float = 90.0
var time_since_last_wave: float = 0.0
var spawn_point: Node3D = null
var target_forge: Node = null


@export var unit_scene_path: String = "res://units/tank.tscn"

func _ready():
    if not spawn_point:
        spawn_point = get_node_or_null("EnemySpawn")

func _process(delta):
    time_since_last_wave += delta
    if time_since_last_wave >= wave_interval:
        spawn_wave()
        time_since_last_wave = 0.0

func spawn_wave():
    if not spawn_point:
        return
    var unit_scene = preload(unit_scene_path)
    for i in range(3):
        var unit = unit_scene.instantiate()
        unit.global_transform.origin = spawn_point.global_transform.origin + Vector3(i*2,0,0)
        unit.team = 1
        unit.attack_target = target_forge
        get_tree().get_current_scene().add_child(unit)
        print("Spawned enemy tank at ", unit.global_transform.origin)

