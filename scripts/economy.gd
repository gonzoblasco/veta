extends Node

class_name Economy

signal changed

var ore: int = 300
var energy: int = 200
var ore_rate: float = 0.0
var energy_rate: float = 0.0

func _ready():
    emit_signal("changed")

func tick(delta: float) -> void:
    ore += int(ore_rate * delta)
    energy += int(energy_rate * delta)
    emit_signal("changed")

func can_afford(ore_cost: int, energy_cost: int) -> bool:
    return ore >= ore_cost and energy >= energy_cost

func spend(ore_cost: int, energy_cost: int) -> bool:
    if can_afford(ore_cost, energy_cost):
        ore -= ore_cost
        energy -= energy_cost
        emit_signal("changed")
        return true
    return false
