extends Node3D

class_name Unit

@export var health: int = 100
@export var speed: float = 5.0
@export var attack_damage: int = 10
@export var attack_range: float = 2.0

func _ready():
    add_to_group("unit")

func move_to(target: Vector3) -> void:
    # Placeholder movement logic
    pass

func attack(target: Node) -> void:
    # Placeholder attack logic
    pass
