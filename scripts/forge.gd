extends Node3D

class_name Forge

# Forge acts as main base, provides network and can be destroyed.
@export var team: int = 0
@export var max_health: int = 1000
var health: int = max_health
@export var network_radius: float = 40.0
# Placement used by extraction multiplier logic
var placement: Vector3 = Vector3.ZERO

signal died(team)

func _ready() -> void:
    # Sync placement with current position
    placement = global_transform.origin

func provides_network() -> bool:
    return true

func take_damage(amount: int) -> void:
    health = max(health - amount, 0)
    if health <= 0:
        emit_signal("died", team)
        queue_free()

func process_tick(delta: float, economy, structures) -> void:
    # Forge does not affect economy directly each tick.
    pass

