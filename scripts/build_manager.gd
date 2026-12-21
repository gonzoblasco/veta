extends Node

class_name BuildManager

const Structure = preload("res://scripts/structure.gd")
const ForgeScript = preload("res://scripts/forge.gd")

# Placement rules shared by the HUD and the tests.
const MAP_HALF_EXTENT := 56.0
const DRILL_SNAP_RADIUS := 5.0
const MIN_STRUCTURE_SPACING := 3.0

var economy = null
# Emitted after a structure is placed and registered. The audio and HUD layers
# listen to this instead of polling the list.
signal structure_built(structure, p_team)
# E9: emitted when a structure becomes operational, either at placement (born
# built) or when its construction timer ends. Audio and the HUD alert use this.
signal structure_completed(structure, p_team)
# Enemy structures tick against their own pool when this is set; otherwise
# they share `economy` (the headless unit tests rely on the shared case).
var enemy_economy = null
var structures: Array = []
# Optional Node3D parent so placed structures are visible in the 3D world.
var world: Node3D = null

# E9: a paid placement starts a construction (Structure.DATA build_time). A
# free_placement (map start infrastructure, enemy base) or instant_build is born
# built; instant_build keeps the cost, for tests and scripted setups.
func place_structure(p_type: int, position: Vector3, vein = null, p_team: int = 0, free_placement: bool = false, instant_build: bool = false) -> bool:
	if economy == null:
		return false
	var data = Structure.DATA.get(p_type, {})
	var ore_cost = data.get("ore_cost", 0)
	var energy_cost = data.get("energy_cost", 0)
	if not free_placement:
		if not economy.can_afford(ore_cost, energy_cost):
			return false
		# Deduct cost
		economy.spend(ore_cost, energy_cost)
	# Create structure instance
	var struct
	if p_type == Structure.Type.FORGE:
		struct = ForgeScript.new(p_team)
	else:
		struct = Structure.new(p_type, vein)
	struct.team = p_team
	struct.placement = position
	struct.position = position
	var constructing: bool = not (free_placement or instant_build) and p_type != Structure.Type.FORGE
	if constructing:
		struct.begin_construction()
	if world:
		world.add_child(struct)
	structures.append(struct)
	if struct.has_signal("built"):
		struct.built.emit()
	structure_built.emit(struct, p_team)
	if struct.get("under_construction") == true:
		struct.construction_completed.connect(_on_construction_completed.bind(p_team))
	else:
		structure_completed.emit(struct, p_team)
	return true

func _on_construction_completed(p_struct, p_team: int) -> void:
	structure_completed.emit(p_struct, p_team)

# Returns {ok, reason, position, vein}. `position` is the resolved spot (a
# drill snaps to the vein centre); `reason` is a short player-facing message.
func validate_placement(p_type: int, position: Vector3) -> Dictionary:
	var data = Structure.DATA.get(p_type, {})
	if data.is_empty():
		return {"ok": false, "reason": "Tipo de estructura desconocido", "position": position, "vein": null}
	if absf(position.x) > MAP_HALF_EXTENT or absf(position.z) > MAP_HALF_EXTENT:
		return {"ok": false, "reason": "Fuera del mapa", "position": position, "vein": null}
	if economy == null or not economy.can_afford(data.get("ore_cost", 0), data.get("energy_cost", 0)):
		return {
			"ok": false,
			"reason": "Sin mena suficiente (%d)" % int(data.get("ore_cost", 0)),
			"position": position,
			"vein": null,
		}

	var resolved := position
	var vein = null
	if p_type == Structure.Type.DRILL:
		vein = find_vein(position)
		if vein == null:
			return {"ok": false, "reason": "El pozo debe ir sobre una veta", "position": position, "vein": null}
		if vein.reserve <= 0:
			return {"ok": false, "reason": "La veta está agotada", "position": position, "vein": vein}
		if vein_has_drill(vein):
			return {"ok": false, "reason": "La veta ya tiene un pozo", "position": position, "vein": vein}
		resolved = vein.global_position

	for s in structures:
		if s == null or not is_instance_valid(s):
			continue
		if not s.has_method("process_tick"):
			continue
		var dist: float = s.placement.distance_to(resolved)
		if dist < MIN_STRUCTURE_SPACING:
			return {"ok": false, "reason": "Hay una estructura demasiado cerca", "position": position, "vein": vein}
	return {"ok": true, "reason": "", "position": resolved, "vein": vein}

func place_structure_checked(p_type: int, position: Vector3, p_team: int = 0) -> Dictionary:
	var check := validate_placement(p_type, position)
	if not check["ok"]:
		return check
	var placed := place_structure(p_type, check["position"], check["vein"], p_team)
	if not placed:
		return {"ok": false, "reason": "No se pudo construir", "position": position, "vein": null}
	check["structure"] = structures[structures.size() - 1]
	return check

func find_vein(position: Vector3):
	if not is_inside_tree():
		return null
	var best = null
	var best_dist := DRILL_SNAP_RADIUS
	for v in get_tree().get_nodes_in_group("ore_vein"):
		if not is_instance_valid(v):
			continue
		var dist: float = v.global_position.distance_to(position)
		if dist <= best_dist:
			best_dist = dist
			best = v
	return best

func vein_has_drill(vein) -> bool:
	for s in structures:
		if s == null or not is_instance_valid(s):
			continue
		if s.has_method("is_drill") and s.is_drill() and s.linked_vein == vein:
			return true
	return false

func get_structures() -> Array:
	return structures

func tick(delta: float) -> void:
	for s in structures:
		if s == null or not is_instance_valid(s):
			continue
		var pool = economy
		if enemy_economy != null and s.team != 0:
			pool = enemy_economy
		s.process_tick(delta, pool, structures)
