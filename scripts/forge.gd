extends Node3D

class_name Forge

# Forge is the base of each faction: network provider and win/lose anchor.
@export var team: int = 0
@export var max_health: int = 1000
@export var network_radius: float = 40.0

var health: int = 0
# Placement used by the extraction network radius logic.
var placement: Vector3 = Vector3.ZERO
# Fractional carry so the +10 energy/s output survives per-frame ticks.
var _energy_accum: float = 0.0

signal died(team)

const TEAM_COLORS = [Color("#D9A21B"), Color("#B04A2A")]
const ENERGY_PER_SECOND: float = 10.0

func _init(p_team: int = 0) -> void:
    team = p_team

func _ready() -> void:
    health = max_health
    placement = global_position
    add_to_group("forge")
    add_to_group("team_%d" % team)
    _build_visual()

func provides_network() -> bool:
    return true

func is_alive() -> bool:
    return health > 0

func is_forge() -> bool:
    return true

func take_damage(amount: int) -> void:
    if health <= 0:
        return
    health = maxi(health - amount, 0)
    if health <= 0:
        die()

func die() -> void:
    if health > 0:
        health = 0
    died.emit(team)
    queue_free()

func process_tick(delta: float, economy, _structures) -> void:
    _energy_accum += ENERGY_PER_SECOND * delta
    var whole := int(_energy_accum)
    if whole > 0:
        _energy_accum -= float(whole)
        economy.energy += whole

func _build_visual() -> void:
    var accent := Color("#D9A21B") if team == 0 else Color("#B04A2A")
    var basalt := Color("#26241F")
    var limestone := Color("#C9B79A")
    var pale := Color("#D5C6AC")
    var iron := Color("#4A443A")

    _add_box("Foundation", Vector3(10.0, 1.8, 10.0), Vector3(0, 0.9, 0), basalt)
    _add_box("Step2", Vector3(8.0, 1.8, 8.0), Vector3(0, 2.4, 0), limestone)
    _add_box("Step3", Vector3(5.4, 1.8, 5.4), Vector3(0, 3.9, 0), pale)
    _add_box("Core", Vector3(2.6, 2.4, 2.6), Vector3(0, 5.7, 0), basalt)
    _add_box("CoreCap", Vector3(2.7, 0.15, 2.7), Vector3(0, 6.95, 0), accent)

    # Corner pylons.
    for sx in [-1.0, 1.0]:
        for sz in [-1.0, 1.0]:
            _add_box("Pylon", Vector3(0.9, 5.0, 0.9), Vector3(sx * 4.4, 2.5, sz * 4.4), iron)
            _add_box("PylonCap", Vector3(1.0, 0.25, 1.0), Vector3(sx * 4.4, 5.1, sz * 4.4), accent)

    # Hazard stripes on the two long faces of the foundation.
    var stripe_x := -3.9
    while stripe_x <= 3.9:
        _add_box("Hazard", Vector3(1.1, 0.45, 0.12), Vector3(stripe_x, 1.3, 5.02), accent)
        _add_box("Hazard", Vector3(1.1, 0.45, 0.12), Vector3(stripe_x, 1.3, -5.02), accent)
        stripe_x += 1.3

    _add_cylinder("StackA", 0.5, 3.2, Vector3(2.8, 3.6, 2.8), basalt, Vector3.ZERO, 10)
    _add_cylinder("StackB", 0.5, 3.2, Vector3(2.8, 3.6, -2.8), basalt, Vector3.ZERO, 10)
    _add_cylinder("StackBand", 0.54, 0.2, Vector3(2.8, 4.4, 2.8), accent, Vector3.ZERO, 10)

    var pick := StaticBody3D.new()
    pick.name = "Pick"
    pick.collision_layer = 1
    pick.collision_mask = 0
    var shape := CollisionShape3D.new()
    shape.name = "Shape"
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(10.0, 8.0, 10.0)
    shape.shape = box_shape
    shape.position.y = 4.0
    pick.add_child(shape)
    add_child(pick)

func _make_material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 1.0
    mat.metallic = 0.0
    return mat

func _add_box(node_name: String, box_size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = box_size
    part.mesh = mesh
    part.material_override = _make_material(color)
    part.position = pos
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
