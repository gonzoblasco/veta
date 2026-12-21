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
        "extraction_bonus": 1.0,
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
var max_health: int = 0
var health: int = 0
var team: int = 0

func _init(p_type: int = Type.DRILL, p_vein = null):
    type = p_type
    var d = DATA.get(type, {})
    ore_cost = d.get("ore_cost", 0)
    energy_cost = d.get("energy_cost", 0)
    power_draw = d.get("power_draw", 0.0)
    network_radius = d.get("network_radius", 0.0)
    extraction_bonus = d.get("extraction_bonus", 1.0)
    health = max_health
    linked_vein = p_vein

func provides_network() -> bool:
    return type == Type.RELAY or type == Type.SOLAR or type == Type.FORGE

func is_drill() -> bool:
    return type == Type.DRILL

func is_refinery() -> bool:
    return type == Type.REFINERY

func is_solar() -> bool:
    return type == Type.SOLAR

static func compute_extraction_multiplier(drill: Structure, structures: Array) -> float:
    var mult = 0.5 # default out-of-network
    # Check network connectivity
    for s in structures:
        if s == drill:
            continue
        if s.provides_network():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                mult = 1.0
                break
    # Check refinery boost
    for s in structures:
        if s.is_refinery():
            var dist = drill.placement.distance_to(s.placement)
            if dist <= s.network_radius:
                mult *= s.extraction_bonus
                break
    return mult

func process_tick(delta: float, economy, structures: Array) -> void:
    if type == Type.DRILL and linked_vein:
        # Power consumption
        var energy_needed = -power_draw * delta
        if economy.energy >= int(energy_needed):
            economy.energy -= int(energy_needed)
            var mult = compute_extraction_multiplier(self, structures)
            var ore_gain = int(linked_vein.extraction_rate * delta * mult)
            # Reduce vein reserve
            linked_vein.reserve = max(linked_vein.reserve - ore_gain, 0)
            economy.ore += ore_gain
            print("DEBUG: mult", mult, "ore_gain", ore_gain)
            print("DEBUG: ore after addition", economy.ore)
        # else not enough energy, does nothing
    elif type == Type.SOLAR:
        economy.energy += int(power_draw * delta)
    elif type == Type.REFINERY:
        # Refinery consumes energy (already accounted by power_draw in tick?)
        economy.energy += int(power_draw * delta) # power_draw is negative, so subtract
    # RELAY has no direct resource effect
