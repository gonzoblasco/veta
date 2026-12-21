extends Node3D

class_name Structure

enum Type { DRILL, RELAY, REFINERY, SOLAR, FORGE }

signal built
# Emitted once, when the construction timer reaches build_time (E9).
signal construction_completed(structure)

# Player-facing names, shared by the build bar, the alerts and the selection card.
const LABELS := {
    Type.DRILL: "POZO",
    Type.RELAY: "REPETIDORA",
    Type.REFINERY: "REFINERIA",
    Type.SOLAR: "SOLAR",
    Type.FORGE: "FORJA",
}

# Static data per structure type
const DATA = {
    Type.DRILL: {
        "ore_cost": 50,
        "energy_cost": 0,
        "power_draw": -5.0, # consumes 5 energy per second
        "network_radius": 0.0,
        "extraction_rate": 10.0,
        "build_time": 8.0
    },
    Type.RELAY: {
        "ore_cost": 0,
        "energy_cost": 0,
        "power_draw": 0.0,
        "network_radius": 30.0,
        "extraction_rate": 0.0,
        "build_time": 5.0
    },
    Type.REFINERY: {
        "ore_cost": 80,
        "energy_cost": 0,
        "power_draw": -2.0, # consumes 2 energy per second
        "network_radius": 20.0,
        "extraction_rate": 0.0,
        "extraction_bonus": 1.5,
        "build_time": 10.0
    },
    Type.SOLAR: {
        "ore_cost": 20,
        "energy_cost": 0,
        "power_draw": 15.0, # generates 15 energy per second
        "network_radius": 25.0,
        "extraction_rate": 0.0,
        "extraction_bonus": 1.0,
        "build_time": 6.0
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

# E9 construction. A structure is born built; BuildManager calls
# begin_construction() for a paid placement. While `under_construction` it does
# not extract, give network or energy, and is drawn translucent with a progress
# bar. build_time and build_progress are in game seconds (the tick delta).
var build_time: float = 0.0
var build_progress: float = 0.0
var under_construction: bool = false
const BUILD_ALPHA := 0.5
const BUILD_BAR_WIDTH := 4.0
var _bar_fill: MeshInstance3D = null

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
    build_time = d.get("build_time", 0.0)
    linked_vein = p_vein

func _ready() -> void:
    add_to_group("structure")
    _build_visual()
    _build_pick()
    if under_construction:
        _build_progress_bar()
        _apply_construction_look()

# Clickable footprint for selection. It sits on the cursor layer (1) like units,
# because fog_of_war.gd writes the layer of every structure pick (1 when visible,
# 0 when a hidden enemy). Selection recognises it by its collider, and orders
# treat a structure hit as ground, so right-clicking a structure still orders
# the ground under the cursor.
func _build_pick() -> void:
    var pick := StaticBody3D.new()
    pick.name = "Pick"
    pick.collision_layer = 1
    pick.collision_mask = 0
    var shape := CollisionShape3D.new()
    shape.name = "Shape"
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(4.4, 6.5, 4.4)
    shape.shape = box_shape
    shape.position.y = 3.25
    pick.add_child(shape)
    add_child(pick)

# --- construction (E9) ---------------------------------------------------

func begin_construction() -> void:
    if build_time <= 0.0:
        return
    under_construction = true
    build_progress = 0.0
    if is_inside_tree():
        _build_progress_bar()
        _apply_construction_look()

func is_built() -> bool:
    return not under_construction

# 0..1; a born-built structure reads 1.
func build_fraction() -> float:
    if not under_construction or build_time <= 0.0:
        return 1.0
    return clampf(build_progress / build_time, 0.0, 1.0)

func _advance_construction(delta: float) -> void:
    build_progress = minf(build_progress + delta, build_time)
    _update_progress_bar()
    if build_progress >= build_time:
        under_construction = false
        _clear_construction_look()
        construction_completed.emit(self)

func provides_network() -> bool:
    if under_construction:
        return false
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

# True when a provider of the same team (repeater, solar, forge) is in radius.
# Only own-team structures count: the enemy base shares this list, so without the
# team check an enemy repeater in radius would change a player drill, and the
# reverse. provides_network() is false while a provider is under construction.
static func is_in_network(drill, structures: Array) -> bool:
    for s in structures:
        if s == drill or s.team != drill.team:
            continue
        if s.has_method("provides_network") and s.provides_network():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                return true
    return false

static func compute_extraction_multiplier(drill: Structure, structures: Array) -> float:
    var mult = 0.5 # default out-of-network
    if is_in_network(drill, structures):
        mult = 1.0
    # Check refinery boost
    for s in structures:
        if s.team != drill.team:
            continue
        if s.get("under_construction") == true:
            continue
        if s.has_method("is_refinery") and s.is_refinery():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                mult *= s.extraction_bonus
                break
    return mult

# Net extraction rate of this drill in mena/s, network and refinery multiplier
# included. The economy tick and the drill panel both read it, so the HUD can
# never show a rate the economy does not apply. 0 when the vein is empty or the
# drill has no energy to run.
func net_extraction_rate(economy, structures: Array) -> float:
    if under_construction:
        return 0.0
    if not is_drill() or linked_vein == null or linked_vein.reserve <= 0:
        return 0.0
    if economy.energy <= 0 and power_draw < 0.0:
        return 0.0
    return linked_vein.extraction_rate * compute_extraction_multiplier(self, structures)

func process_tick(delta: float, economy, structures: Array) -> void:
    if under_construction:
        _advance_construction(delta)
        return
    match type:
        Type.DRILL:
            _tick_drill(delta, economy, structures)
        Type.SOLAR, Type.REFINERY:
            _tick_power(delta, economy)

func _tick_drill(delta: float, economy, structures: Array) -> void:
    # Empty vein or no energy both give rate 0: nothing is extracted.
    var rate: float = net_extraction_rate(economy, structures)
    if rate <= 0.0:
        return
    _ore_accum += rate * delta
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
    var accent := Color("#D9A21B") if team == 0 else Color("#B04A2A")
    var basalt := Color("#26241F")
    var limestone := Color("#C9B79A")
    var ceramic := Color("#E9E3D6")
    var iron := Color("#4A443A")

    match type:
        Type.DRILL:
            _add_box("Pad", Vector3(4.0, 0.3, 4.0), Vector3(0, 0.15, 0), basalt)
            _add_box("Deck", Vector3(3.1, 0.2, 3.1), Vector3(0, 0.4, 0), limestone)
            # Two A-frames: legs lean towards the centre line so the derrick
            # reads as a triangle from any side.
            for sx in [-1.0, 1.0]:
                for sz in [-1.0, 1.0]:
                    _add_box("Leg", Vector3(0.3, 4.6, 0.3),
                        Vector3(sx * 0.9, 2.35, sz * 0.55), iron,
                        Vector3(-sz * 7.0, 0, 0))
                _add_box("Brace", Vector3(0.18, 0.18, 1.6),
                    Vector3(sx * 0.9, 1.9, 0), iron, Vector3(0, 0, 0))
            _add_box("Header", Vector3(2.4, 0.3, 0.3), Vector3(0, 4.55, 0), iron)
            _add_box("HeaderZ", Vector3(0.3, 0.3, 1.5), Vector3(0, 4.55, 0), iron)
            _add_cylinder("Pulley", 0.38, 0.3, Vector3(0, 4.25, 0), accent, Vector3(0, 0, 90), 10)
            _add_box("Cable", Vector3(0.08, 3.6, 0.08), Vector3(0, 2.3, 0), basalt)
            _add_box("Winch", Vector3(0.9, 0.6, 0.8), Vector3(0, 0.8, 0.9), iron)
            _add_box("Stripe", Vector3(3.2, 0.08, 0.22), Vector3(0, 0.52, -1.55), accent)
        Type.RELAY:
            _add_box("Pad", Vector3(2.8, 0.25, 2.8), Vector3(0, 0.13, 0), basalt)
            # Tapered lattice: 2.2 m at the base, 0.5 m at the top.
            for sx in [-1.0, 1.0]:
                for sz in [-1.0, 1.0]:
                    _add_box("Leg", Vector3(0.2, 5.1, 0.2),
                        Vector3(sx * 0.675, 2.55, sz * 0.675), iron,
                        Vector3(-sz * 7.5, 0, sx * 7.5))
            for y in [1.5, 3.0, 4.5]:
                var hw: float = 1.1 - 0.85 * (y / 5.0)
                _add_box("BraceX", Vector3(2.0 * hw, 0.16, 0.16), Vector3(0, y, hw), iron)
                _add_box("BraceX", Vector3(2.0 * hw, 0.16, 0.16), Vector3(0, y, -hw), iron)
                _add_box("BraceZ", Vector3(0.16, 0.16, 2.0 * hw), Vector3(hw, y, 0), iron)
                _add_box("BraceZ", Vector3(0.16, 0.16, 2.0 * hw), Vector3(-hw, y, 0), iron)
            _add_cylinder("Tip", 0.1, 0.9, Vector3(0, 5.6, 0), iron, Vector3.ZERO, 8)
            _add_box("Lamp", Vector3(0.4, 0.4, 0.4), Vector3(0, 6.1, 0), accent)
        Type.REFINERY:
            _add_box("Slab", Vector3(5.2, 0.3, 4.8), Vector3(0, 0.15, 0), basalt)
            for sx in [-1.0, 1.0]:
                _add_cylinder("Tank", 1.15, 2.8, Vector3(sx * 1.3, 1.55, 0), limestone, Vector3.ZERO, 12)
                _add_cylinder("TankCap", 1.2, 0.18, Vector3(sx * 1.3, 3.02, 0), ceramic, Vector3.ZERO, 12)
            _add_cylinder("Pipe", 0.3, 2.6, Vector3(0, 2.2, 0), iron, Vector3(0, 0, 90), 8)
            _add_cylinder("PipeBand", 0.34, 0.2, Vector3(0.4, 2.2, 0), accent, Vector3(0, 0, 90), 8)
            _add_cylinder("Stack", 0.55, 5.0, Vector3(2.0, 2.5, 1.2), basalt, Vector3.ZERO, 10)
            _add_cylinder("StackBand", 0.6, 0.22, Vector3(2.0, 3.6, 1.2), accent, Vector3.ZERO, 10)
            _add_cylinder("StackCap", 0.62, 0.14, Vector3(2.0, 5.05, 1.2), iron, Vector3.ZERO, 10)
            _add_box("Valve", Vector3(0.5, 0.5, 0.5), Vector3(0, 2.2, -1.25), accent)
        Type.SOLAR:
            _add_box("Frame", Vector3(4.8, 0.22, 3.8), Vector3(0, 0.11, 0), basalt)
            for sx in [-1.0, 1.0]:
                for sz in [-1.0, 1.0]:
                    _add_box("Post", Vector3(0.14, 0.9, 0.14),
                        Vector3(sx * 2.0, 0.6, sz * 1.5), iron)
            for i in range(3):
                var z := -1.15 + float(i) * 1.15
                _add_box("Panel", Vector3(4.2, 0.1, 1.05), Vector3(0, 1.25, z), ceramic, Vector3(-28, 0, 0))
            _add_box("Rail", Vector3(4.3, 0.12, 0.12), Vector3(0, 1.02, 1.4), accent)
        _:
            _add_box("Body", Vector3(2.6, 1.6, 2.6), Vector3(0, 0.8, 0), limestone)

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

# --- construction visual (E9) --------------------------------------------

# Translucent body while building: every mesh part gets an alpha material. Parts
# own their material (see _make_material), so nothing is shared with other nodes.
func _apply_construction_look() -> void:
    for child in get_children():
        if child is MeshInstance3D and child != _bar_fill and child.name != "BuildBarBack" and child.material_override is StandardMaterial3D:
            var mat: StandardMaterial3D = child.material_override
            mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            mat.albedo_color.a = BUILD_ALPHA

func _clear_construction_look() -> void:
    for child in get_children():
        if child is MeshInstance3D and child.name != "BuildBarBack" and child != _bar_fill and child.material_override is StandardMaterial3D:
            var mat: StandardMaterial3D = child.material_override
            mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
            mat.albedo_color.a = 1.0
    for node_name in ["BuildBarBack", "BuildBarFill"]:
        var bar := get_node_or_null(node_name)
        if bar != null:
            bar.queue_free()
    _bar_fill = null

# Billboard bar above the structure: a dark back quad and an amber fill whose
# width follows the progress. Billboard keeps it facing the yawed RTS camera.
func _build_progress_bar() -> void:
    if _bar_fill != null:
        return
    var back := _make_bar_quad("BuildBarBack", Vector2(BUILD_BAR_WIDTH + 0.16, 0.56), Color("#26241F"), 0)
    back.position = Vector3(0, 6.8, 0)
    _bar_fill = _make_bar_quad("BuildBarFill", Vector2(0.01, 0.4), Color("#D9A21B"), 1)
    _bar_fill.position = Vector3(0, 6.8, 0)
    _update_progress_bar()

func _make_bar_quad(node_name: String, quad_size: Vector2, color: Color, priority: int) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var quad := QuadMesh.new()
    quad.size = quad_size
    part.mesh = quad
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    mat.no_depth_test = true
    mat.render_priority = priority
    part.material_override = mat
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    return part

func _update_progress_bar() -> void:
    if _bar_fill == null or not is_instance_valid(_bar_fill):
        return
    var quad: QuadMesh = _bar_fill.mesh
    var width := maxf(BUILD_BAR_WIDTH * build_fraction(), 0.01)
    quad.size = Vector2(width, 0.4)
    # Anchored at the left end of the back quad.
    quad.center_offset = Vector3(-(BUILD_BAR_WIDTH - width) * 0.5, 0, 0)
