extends Node3D

class_name OreVein

@export var total_reserve: int = 1000
@export var extraction_rate: int = 10 # per second

func _process(delta):
    # Simple extraction simulation; pretend we have a drill attached.
    pass
