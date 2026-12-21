extends Node

class_name BuildManager

const Structure = preload("res://scripts/structure.gd")
const Forge = preload("res://scripts/forge.gd")

var economy = null
var structures: Array = []

func _init():
    # No initialization needed; economy will be assigned after creation.
    pass

func place_structure(p_type: int, position: Vector3, vein = null) -> bool:
    var data = Structure.DATA.get(p_type, {})
    var ore_cost = data.get("ore_cost", 0)
    var energy_cost = data.get("energy_cost", 0)
    if not economy.can_afford(ore_cost, energy_cost):
        return false
    # Deduct cost
    economy.spend(ore_cost, energy_cost)
    # Create structure instance
    if p_type == Structure.Type.FORGE:
        var struct = Forge.new()
        struct.placement = position
        # Set forge team based on placement? For now default team 0; tests set team later
        structures.append(struct)
        return true
    else:
        var struct = Structure.new(p_type, vein)
        struct.placement = position
        structures.append(struct)
        return true

func get_structures() -> Array:
    return structures

func tick(delta: float) -> void:
    for s in structures:
        s.process_tick(delta, economy, structures)

