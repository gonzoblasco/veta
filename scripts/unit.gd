extends Node3D

class_name Unit

# Team: 0 = player, 1 = enemy
@export var team: int = 0
# Maximum health (can be overridden in scenes). This also sets initial current health.
@export var max_health: int = 100
var current_health: int

@export var speed: float = 5.0
@export var damage: int = 10
@export var attack_range: float = 2.0
@export var attack_cooldown: float = 1.0

var attack_timer: float = 0.0
var move_target: Vector3 = Vector3.ZERO
var attack_target: Node = null

signal died(unit)

func _ready() -> void:
    # Initialize current health to max_health (set via setter if overridden)
    current_health = max_health
    add_to_group("unit")



func _physics_process(delta: float) -> void:
    # Cooldown timer update
    attack_timer = max(attack_timer - delta, 0.0)
    if attack_target and is_instance_valid(attack_target):
        var target_pos = attack_target.global_transform.origin
        var distance = global_transform.origin.distance_to(target_pos)
        if distance <= attack_range:
            # In range – attack if cooldown ready
            if attack_timer <= 0.0:
                attack_target.take_damage(damage)
                attack_timer = attack_cooldown
        else:
            # Move towards target
            _move_towards(target_pos, delta)
    elif move_target != Vector3.ZERO:
        _move_towards(move_target, delta)
    # else idle

func _move_towards(target_pos: Vector3, delta: float) -> void:
    var dir = (target_pos - global_transform.origin)
    var distance = dir.length()
    if distance < 0.01:
        return
    dir = dir.normalized()
    var travel = speed * delta
    if travel >= distance:
        # Snap to target
        global_transform.origin = target_pos
        move_target = Vector3.ZERO
    else:
        global_transform.origin += dir * travel

func take_damage(amount: int) -> void:
    current_health = max(current_health - amount, 0)
    if current_health <= 0:
        die()

func die() -> void:
    emit_signal("died", self)
    queue_free()

