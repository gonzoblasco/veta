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
    var base := MeshInstance3D.new()
    base.name = "Base"
    var cyl := CylinderMesh.new()
    cyl.top_radius = 5.0
    cyl.bottom_radius = 7.0
    cyl.height = 4.0
    cyl.radial_segments = 8
    base.mesh = cyl
    var mat := StandardMaterial3D.new()
    mat.albedo_color = TEAM_COLORS[team % TEAM_COLORS.size()]
    mat.roughness = 1.0
    mat.metallic = 0.0
    base.material_override = mat
    base.position.y = 2.0
    add_child(base)

    var core := MeshInstance3D.new()
    core.name = "Core"
    var box := BoxMesh.new()
    box.size = Vector3(2.6, 3.2, 2.6)
    core.mesh = box
    var core_mat := StandardMaterial3D.new()
    core_mat.albedo_color = Color("#26241F")
    core_mat.roughness = 1.0
    core.material_override = core_mat
    core.position.y = 5.2
    add_child(core)

    var pick := StaticBody3D.new()
    pick.name = "Pick"
    pick.collision_layer = 1
    pick.collision_mask = 0
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(10.0, 8.0, 10.0)
    shape.shape = box_shape
    shape.position.y = 4.0
    pick.add_child(shape)
    add_child(pick)
