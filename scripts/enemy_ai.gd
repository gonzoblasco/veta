extends Node

class_name EnemyAI

var wave_interval: float = 90.0
var time_since_last_wave: float = 0.0

func _process(delta):
    time_since_last_wave += delta
    if time_since_last_wave >= wave_interval:
        spawn_wave()
        time_since_last_wave = 0.0

func spawn_wave():
    # Very simple: instance some enemy units at a spawn point.
    var spawn_point = get_node_or_null("/root/Main/EnemySpawn")
    if not spawn_point:
        return
    var unit_scene = preload("res://units/tank.tscn")
    for i in range(3):
        var unit = unit_scene.instantiate()
        unit.global_transform.origin = spawn_point.global_transform.origin + Vector3(i*2,0,0)
        get_tree().get_current_scene().add_child(unit)
        print("Spawned enemy tank at ", unit.global_transform.origin)
