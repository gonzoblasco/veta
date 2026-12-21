extends Node

class_name BuildManager

const Structure = preload("res://scripts/structure.gd")
const Forge = preload("res://scripts/forge.gd")

var economy = null
var structures: Array = []
# Optional Node3D parent so placed structures are visible in the 3D world.
var world: Node3D = null

func _init():
    # No initialization needed; economy will be assigned after creation.
    pass

func place_structure(p_type: int, position: Vector3, vein = null, p_team: int = 0) -> bool:
    var data = Structure.DATA.get(p_type, {})
    var ore_cost = data.get("ore_cost", 0)
    var energy_cost = data.get("energy_cost", 0)
    if not economy.can_afford(ore_cost, energy_cost):
        return false
    # Deduct cost
    economy.spend(ore_cost, energy_cost)
    # Create structure instance
    var struct
    if p_type == Structure.Type.FORGE:
        struct = Forge.new(p_team)
    else:
        struct = Structure.new(p_type, vein)
    struct.placement = position
    struct.position = position
    if world:
        world.add_child(struct)
    structures.append(struct)
    return true

func get_structures() -> Array:
    return structures

func tick(delta: float) -> void:
    for s in structures:
        s.process_tick(delta, economy, structures)
