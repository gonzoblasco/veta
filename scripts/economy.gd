extends Node

class_name Economy

var total_ore: int = 0
var total_energy: int = 0
var net_ore_rate: int = 0
var net_energy_rate: int = 0

func _process(delta):
    total_ore += int(net_ore_rate * delta)
    total_energy += int(net_energy_rate * delta)
    # This is placeholders; actual rates updated by structures.
