extends Node3D

class_name OreVein

signal depleted

@export var reserve: int = 1000
@export var extraction_rate: float = 10.0 # per second

func _ready() -> void:
    add_to_group("ore_vein")

func extract(delta: float) -> float:
    if reserve <= 0:
        return 0.0
    var amount = extraction_rate * delta
    if amount > reserve:
        amount = reserve
    reserve -= int(amount)
    if reserve <= 0:
        emit_signal("depleted")
    return amount

func is_depleted() -> bool:
    return reserve <= 0

