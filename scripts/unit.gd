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
    var body_color: Color = TEAM_COLORS[team % TEAM_COLORS.size()]
    var dark := Color("#26241F")
    var trim := Color("#E9E3D6") if team == 0 else Color("#C9B79A")
    var iron := Color("#4A443A")
    var size := Vector3(1.9, 1.1, 2.2)

    match unit_type:
        "tank":
            size = Vector3(2.9, 1.6, 3.2)
            _add_box("Hull", Vector3(2.2, 0.75, 3.0), Vector3(0, 0.72, 0), body_color)
            _add_box("TrackL", Vector3(0.55, 0.5, 3.1), Vector3(-1.15, 0.32, 0), dark)
            _add_box("TrackR", Vector3(0.55, 0.5, 3.1), Vector3(1.15, 0.32, 0), dark)
            _add_box("Glacis", Vector3(1.9, 0.45, 0.8), Vector3(0, 1.05, -1.0), body_color)
            _add_box("Turret", Vector3(1.7, 0.55, 1.6), Vector3(0, 1.3, 0.2), body_color)
            _add_box("Barrel", Vector3(0.22, 0.22, 1.9), Vector3(0, 1.35, -1.35), iron)
            _add_box("Stripe", Vector3(2.24, 0.1, 0.4), Vector3(0, 1.12, 1.0), trim)
            _add_box("Exhaust", Vector3(0.2, 0.55, 0.2), Vector3(-0.8, 1.6, 0.9), iron)
        "artillery":
            size = Vector3(2.4, 1.7, 3.4)
            _add_box("Hull", Vector3(2.0, 0.65, 2.6), Vector3(0, 0.62, 0), body_color)
            _add_box("TrackL", Vector3(0.5, 0.45, 2.7), Vector3(-1.05, 0.28, 0), dark)
            _add_box("TrackR", Vector3(0.5, 0.45, 2.7), Vector3(1.05, 0.28, 0), dark)
            _add_box("Mount", Vector3(1.2, 0.4, 1.2), Vector3(0, 1.05, 0.1), iron)
            _add_box("Barrel", Vector3(0.24, 0.24, 3.5), Vector3(0, 1.55, -0.5), body_color, Vector3(-18, 0, 0))
            _add_cylinder("Recoil", 0.26, 0.8, Vector3(0, 1.32, 0.6), iron, Vector3(90, 0, 0), 8)
            _add_box("StabilizerL", Vector3(0.16, 0.16, 1.3), Vector3(-1.05, 0.8, 1.1), trim, Vector3(10, 0, 40))
            _add_box("StabilizerR", Vector3(0.16, 0.16, 1.3), Vector3(1.05, 0.8, 1.1), trim, Vector3(10, 0, -40))
            _add_box("Stripe", Vector3(2.05, 0.1, 0.35), Vector3(0, 0.98, 0.95), trim)
        "constructor":
            size = Vector3(2.2, 2.0, 2.6)
            _add_box("Hull", Vector3(1.9, 0.7, 2.4), Vector3(0, 0.65, 0), body_color)
            _add_box("TrackL", Vector3(0.5, 0.45, 2.5), Vector3(-1.0, 0.3, 0), dark)
            _add_box("TrackR", Vector3(0.5, 0.45, 2.5), Vector3(1.0, 0.3, 0), dark)
            _add_box("Cab", Vector3(0.95, 0.8, 0.95), Vector3(0.45, 1.35, -0.5), body_color)
            _add_box("Window", Vector3(0.6, 0.35, 0.06), Vector3(0.45, 1.45, -1.0), dark)
            _add_cylinder("CraneBase", 0.42, 0.35, Vector3(-0.35, 1.15, 0.55), iron, Vector3.ZERO, 8)
            _add_box("CraneArm", Vector3(0.2, 0.2, 2.8), Vector3(-0.35, 1.95, 0.85), body_color, Vector3(-42, 0, 0))
            _add_box("Hook", Vector3(0.26, 0.5, 0.26), Vector3(-0.35, 2.75, -0.4), trim)
            _add_box("Counterweight", Vector3(0.7, 0.5, 0.55), Vector3(-0.35, 1.25, 1.45), dark)
            _add_box("Stripe", Vector3(1.95, 0.1, 0.35), Vector3(0, 1.02, -0.85), trim)
        _:
            size = Vector3(1.9, 1.1, 2.2)
            var wedge := PrismMesh.new()
            wedge.size = Vector3(1.5, 0.7, 2.0)
            var hull := MeshInstance3D.new()
            hull.name = "Hull"
            hull.mesh = wedge
            hull.material_override = _make_material(body_color)
            hull.position = Vector3(0, 0.35, 0)
            add_child(hull)
            _add_box("SkidL", Vector3(0.3, 0.22, 2.1), Vector3(-0.65, 0.13, 0), dark)
            _add_box("SkidR", Vector3(0.3, 0.22, 2.1), Vector3(0.65, 0.13, 0), dark)
            _add_box("Nose", Vector3(0.9, 0.14, 0.25), Vector3(0, 0.45, -0.95), trim)
            _add_box("Antenna", Vector3(0.05, 0.9, 0.05), Vector3(0.55, 0.95, 0.6), iron)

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

func _make_material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 1.0
    mat.metallic = 0.0
    return mat

func _add_box(node_name: String, box_size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = box_size
    part.mesh = mesh
    part.material_override = _make_material(color)
    part.position = pos
    part.rotation_degrees = rot_deg
    add_child(part)
    return part

func _add_cylinder(node_name: String, radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, segments: int = 10) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = segments
    part.mesh = mesh
    part.material_override = _make_material(color)
    part.position = pos
    part.rotation_degrees = rot_deg
    add_child(part)
    return part
