extends Node3D

class_name Structure

enum Type { DRILL, RELAY, REFINERY, SOLAR, FORGE }

signal built

# Static data per structure type
const DATA = {
    Type.DRILL: {
        "ore_cost": 50,
        "energy_cost": 0,
        "power_draw": -5.0, # consumes 5 energy per second
        "network_radius": 0.0,
        "extraction_rate": 10.0
    },
    Type.RELAY: {
        "ore_cost": 0,
        "energy_cost": 0,
        "power_draw": 0.0,
        "network_radius": 30.0,
        "extraction_rate": 0.0
    },
    Type.REFINERY: {
        "ore_cost": 80,
        "energy_cost": 0,
        "power_draw": -2.0, # consumes 2 energy per second
        "network_radius": 20.0,
        "extraction_rate": 0.0,
        "extraction_bonus": 1.5
    },
    Type.SOLAR: {
        "ore_cost": 20,
        "energy_cost": 0,
        "power_draw": 15.0, # generates 15 energy per second
        "network_radius": 25.0,
        "extraction_rate": 0.0,
        "extraction_bonus": 1.0
    },
    Type.FORGE: {
        "ore_cost": 0,
        "energy_cost": 0,
        "power_draw": 0.0,
        "network_radius": 40.0,
        "extraction_rate": 0.0,
        "max_health": 1000
    }
}

var type: int = Type.DRILL
var ore_cost: int = 0
var energy_cost: int = 0
var power_draw: float = 0.0
var network_radius: float = 0.0
var extraction_bonus: float = 1.0
var linked_vein = null
var placement: Vector3 = Vector3.ZERO

# Additional fields for health and team (used by FORGE)
var max_health: int = 100
var health: int = 0
var team: int = 0

# Fractional carry so per-frame ticks do not round production down to zero.
var _ore_accum: float = 0.0
var _energy_accum: float = 0.0
var _vein_emptied: bool = false

func _init(p_type: int = Type.DRILL, p_vein = null):
    type = p_type
    var d = DATA.get(type, {})
    ore_cost = d.get("ore_cost", 0)
    energy_cost = d.get("energy_cost", 0)
    power_draw = d.get("power_draw", 0.0)
    network_radius = d.get("network_radius", 0.0)
    extraction_bonus = d.get("extraction_bonus", 1.0)
    max_health = d.get("max_health", 100)
    health = max_health
    linked_vein = p_vein

func _ready() -> void:
    add_to_group("structure")
    _build_visual()

func provides_network() -> bool:
    return type == Type.RELAY or type == Type.SOLAR or type == Type.FORGE

func is_drill() -> bool:
    return type == Type.DRILL

func is_refinery() -> bool:
    return type == Type.REFINERY

func is_solar() -> bool:
    return type == Type.SOLAR

func is_forge() -> bool:
    return false

func extraction_rate() -> float:
    var d = DATA.get(type, {})
    return d.get("extraction_rate", 0.0)

static func compute_extraction_multiplier(drill: Structure, structures: Array) -> float:
    var mult = 0.5 # default out-of-network
    # Check network connectivity
    for s in structures:
        if s == drill:
            continue
        if s.has_method("provides_network") and s.provides_network():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                mult = 1.0
                break
    # Check refinery boost
    for s in structures:
        if s.has_method("is_refinery") and s.is_refinery():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                mult *= s.extraction_bonus
                break
    return mult

func process_tick(delta: float, economy, structures: Array) -> void:
    match type:
        Type.DRILL:
            _tick_drill(delta, economy, structures)
        Type.SOLAR, Type.REFINERY:
            _tick_power(delta, economy)

func _tick_drill(delta: float, economy, structures: Array) -> void:
    if linked_vein == null or linked_vein.reserve <= 0:
        return
    # A drill with no energy available does not extract.
    if economy.energy <= 0 and power_draw < 0.0:
        return
    var mult: float = compute_extraction_multiplier(self, structures)
    _ore_accum += linked_vein.extraction_rate * delta * mult
    var granted := int(_ore_accum)
    if granted > 0:
        _ore_accum -= float(granted)
        granted = mini(granted, linked_vein.reserve)
        linked_vein.reserve -= granted
        economy.ore += granted
        _spend_energy(delta, economy)
        if linked_vein.reserve <= 0 and not _vein_emptied:
            _vein_emptied = true
            linked_vein.depleted.emit()

func _tick_power(delta: float, economy) -> void:
    _energy_accum += power_draw * delta
    var whole := int(_energy_accum)
    if whole > 0:
        _energy_accum -= float(whole)
        economy.energy += whole
    elif whole < 0:
        _energy_accum -= float(whole)
        economy.energy = maxi(economy.energy + whole, 0)

func _spend_energy(delta: float, economy) -> void:
    _energy_accum += power_draw * delta
    var whole := int(_energy_accum)
    if whole < 0:
        _energy_accum -= float(whole)
        economy.energy = maxi(economy.energy + whole, 0)

func _build_visual() -> void:
    var height := 1.6
    var radius := 1.4
    match type:
        Type.DRILL:
            height = 2.2
            radius = 1.2
        Type.RELAY:
            height = 3.6
            radius = 0.5
        Type.REFINERY:
            height = 2.8
            radius = 2.0
        Type.SOLAR:
            height = 0.6
            radius = 2.4
        Type.FORGE:
            height = 4.0
            radius = 5.0

    var body := MeshInstance3D.new()
    body.name = "Body"
    var cyl := CylinderMesh.new()
    cyl.top_radius = radius * 0.8
    cyl.bottom_radius = radius
    cyl.height = height
    cyl.radial_segments = 8
    body.mesh = cyl
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#C9B79A") if type != Type.SOLAR else Color("#E9E3D6")
    mat.roughness = 1.0
    mat.metallic = 0.0
    body.material_override = mat
    body.position.y = height * 0.5
    add_child(body)

    if type == Type.RELAY:
        var mast := MeshInstance3D.new()
        mast.name = "Mast"
        var box := BoxMesh.new()
        box.size = Vector3(0.3, 1.2, 0.3)
        mast.mesh = box
        mast.material_override = StandardMaterial3D.new()
        mast.material_override.albedo_color = Color("#D9A21B")
        mast.position.y = height + 0.6
        add_child(mast)
