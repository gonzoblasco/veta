extends Node3D

class_name Unit

# Team: 0 = player (Helix), 1 = enemy (Oxido)
@export var team: int = 0

@export var max_health: int = 100
var current_health: int = 0

@export var speed: float = 5.0
@export var damage: int = 10
@export var attack_range: float = 2.0
@export var attack_cooldown: float = 1.0

# explorer / tank / artillery / constructor
@export var unit_type: String = "explorer"
# How far the unit looks for a hostile target on its own.
@export var detect_radius: float = 12.0

var attack_timer: float = 0.0
var move_target: Vector3 = Vector3.ZERO
var has_move_target: bool = false
# An attack-move keeps scanning for targets while it advances; a plain move
# still defends itself but does not chase.
var attack_move: bool = false
var attack_target: Node3D = null
var _scan_timer: float = 0.0

signal died(unit)

const TEAM_COLORS = [Color("#D9A21B"), Color("#B04A2A")] # Helix amber, Oxido rust

func _ready() -> void:
    current_health = max_health
    add_to_group("unit")
    add_to_group("team_%d" % team)
    _build_visual()

func _physics_process(delta: float) -> void:
    if current_health <= 0:
        return
    attack_timer = maxf(attack_timer - delta, 0.0)
    _scan_for_target(delta)

    if _valid_target():
        var target_pos: Vector3 = attack_target.global_position
        var distance := global_position.distance_to(target_pos)
        if distance <= attack_range:
            # In range: hold position and fire when the cooldown allows it.
            has_move_target = false
            if attack_timer <= 0.0 and damage > 0:
                attack_target.take_damage(damage)
                attack_timer = attack_cooldown
        else:
            _move_towards(target_pos, delta)
    elif has_move_target:
        _move_towards(move_target, delta)

func _valid_target() -> bool:
    return attack_target != null and is_instance_valid(attack_target)

func _scan_for_target(delta: float) -> void:
    if _valid_target():
        var keep := global_position.distance_to(attack_target.global_position) <= detect_radius * 1.5
        if keep:
            return
        attack_target = null
    _scan_timer = maxf(_scan_timer - delta, 0.0)
    if _scan_timer > 0.0:
        return
    _scan_timer = 0.5
    var best: Node3D = null
    var best_dist := detect_radius
    for candidate in get_tree().get_nodes_in_group("team_%d" % (1 - team)):
        if not (candidate is Node3D) or not is_instance_valid(candidate):
            continue
        if not candidate.has_method("take_damage"):
            continue
        var dist: float = global_position.distance_to(candidate.global_position)
        if dist <= best_dist:
            best_dist = dist
            best = candidate
    if best != null:
        attack_target = best

func _move_towards(target_pos: Vector3, delta: float) -> void:
    var dir := target_pos - global_position
    var distance := dir.length()
    if distance < 0.01:
        has_move_target = false
        return
    var travel := speed * delta
    if travel >= distance:
        global_position = target_pos
        has_move_target = false
    else:
        global_position += dir.normalized() * travel

func move_to(target_pos: Vector3, p_attack_move: bool = false) -> void:
    move_target = target_pos
    has_move_target = true
    attack_move = p_attack_move

func take_damage(amount: int) -> void:
    if current_health <= 0:
        return
    current_health = maxi(current_health - amount, 0)
    if current_health <= 0:
        die()

func die() -> void:
    if current_health > 0:
        current_health = 0
    died.emit(self)
    queue_free()

func _build_visual() -> void:
    var size := Vector3(1.2, 0.8, 1.4)
    match unit_type:
        "tank":
            size = Vector3(1.9, 1.0, 2.5)
        "artillery":
            size = Vector3(1.6, 0.9, 2.2)
        "constructor":
            size = Vector3(1.4, 0.9, 1.8)
        _:
            size = Vector3(1.0, 0.6, 1.2)

    var body := MeshInstance3D.new()
    body.name = "Body"
    var box := BoxMesh.new()
    box.size = size
    body.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = TEAM_COLORS[team % TEAM_COLORS.size()]
    mat.roughness = 1.0
    mat.metallic = 0.0
    body.material_override = mat
    body.position.y = size.y * 0.5
    add_child(body)

    if unit_type == "artillery":
        var barrel := MeshInstance3D.new()
        barrel.name = "Barrel"
        var barrel_mesh := BoxMesh.new()
        barrel_mesh.size = Vector3(0.25, 0.25, 1.6)
        barrel.mesh = barrel_mesh
        barrel.material_override = mat
        barrel.position = Vector3(0.0, size.y * 0.85, -size.z * 0.55)
        add_child(barrel)

    # Collision so the RTS cursor can pick the unit.
    var pick := StaticBody3D.new()
    pick.name = "Pick"
    pick.collision_layer = 1
    pick.collision_mask = 0
    var shape := CollisionShape3D.new()
    shape.name = "Shape"
    var box_shape := BoxShape3D.new()
    box_shape.size = size
    shape.shape = box_shape
    shape.position.y = size.y * 0.5
    pick.add_child(shape)
    add_child(pick)
