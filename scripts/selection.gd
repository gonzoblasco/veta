extends Node3D

class_name SelectionManager

# RTS selection and orders for the E3 slice.
# - Left click: pick a unit (ray against the unit body) or clear on terrain.
# - Left drag: box select the player units inside the rectangle. The box is
#   drawn on a CanvasLayer so it stays visible over the 3D view.
# - Right click: move order. Shift + right click: attack-move.
# - Right click on a hostile: focus fire.
# - Ctrl + 1..9: assign control group. 1..9: recall control group.
# Selected player units get a yellow ring; hostile selection gets rust red.

signal selection_changed
signal order_issued(kind: String, point: Vector3)

const GROUP_SLOTS := 9
const DRAG_THRESHOLD := 8.0
const UnitScript = preload("res://scripts/unit.gd")
# A group order spreads its destinations around the goal; this is the floor of that
# disc, so small groups stay compact.
const GROUP_SPREAD_RADIUS := 1.5
# Weight of the arrival-order term in the destination assignment (1/m). The cost of
# sending a unit to a destination is the distance walked plus WEIGHT x (the unit's
# distance to the group's goal) x (depth of the destination beyond the goal, along
# the approach). Far units pay more for deep slots, so the units already close take
# the deep slots and the ones still coming take the near slots: the lattice fills
# from the back to the front and nobody squeezes through a settled unit. Measured
# stable between 0,01 and 0,4; without the term the 100-unit case fails.
const ARRIVAL_ORDER_WEIGHT := 0.08
# Sweeps of the pairwise-swap repair of the assignment (it stops earlier when a
# sweep changes nothing).
const ASSIGN_SWEEPS := 40
# Groups up to this size get the optimal assignment; larger ones the greedy fill
# plus pairwise-swap repair (the optimal one costs too much per order).
const ASSIGN_EXACT_MAX := 48
const OWN_COLOR := Color("#D9A21B")
const ENEMY_COLOR := Color("#D9432F")
# Physics layer of the cursor rays: units, structure picks and terrain.
const UNIT_LAYER := 1

var selected_units: Array = []
# Own structure picked by click (E8). Structures take no orders, so while one
# is selected selected_units stays empty.
var selected_structure = null
var groups: Dictionary = {}
var camera: Camera3D = null
var input_enabled: bool = true
var enabled: bool = true

var _drag_start: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_rect: Control = null
var _rings: Array = []

class DragRect extends Control:
	var box := Rect2()

	func _draw() -> void:
		if box.size.x < 1.0 and box.size.y < 1.0:
			return
		draw_rect(box, Color(0.851, 0.635, 0.106, 0.16), true)
		draw_rect(box, Color("#D9A21B"), false, 1.0)

func _ready() -> void:
	add_to_group("selection_manager")
	if camera == null:
		camera = get_viewport().get_camera_3d()
	_build_overlay()

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SelectionOverlay"
	layer.layer = 5
	add_child(layer)
	_drag_rect = DragRect.new()
	_drag_rect.name = "DragRect"
	_drag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_drag_rect)

# --- input ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or not input_enabled:
		return
	if event is InputEventKey:
		_handle_group_key(event)
		return
	if not (event is InputEventMouseButton) or not event.pressed:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and _dragging:
			_finish_drag(event.position)
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		_drag_start = event.position
		_dragging = true
		if _drag_rect != null:
			_drag_rect.box = Rect2(_drag_start, Vector2.ZERO)
			_drag_rect.queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		var attack_move: bool = event.shift_pressed
		_issue_order(event.position, attack_move)
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# Mouse release and drag motion need to arrive even while a click is being
	# held; the press is consumed above.
	if not enabled or not input_enabled:
		return
	if event is InputEventMouseMotion and _dragging:
		if _drag_rect != null:
			_drag_rect.box = Rect2(_drag_start, Vector2.ZERO).expand(event.position)
			_drag_rect.queue_redraw()

func _handle_group_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	var slot := 0
	match event.keycode:
		KEY_1: slot = 1
		KEY_2: slot = 2
		KEY_3: slot = 3
		KEY_4: slot = 4
		KEY_5: slot = 5
		KEY_6: slot = 6
		KEY_7: slot = 7
		KEY_8: slot = 8
		KEY_9: slot = 9
		_: return
	if event.ctrl_pressed or event.meta_pressed:
		assign_group(slot)
	else:
		recall_group(slot)
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not _dragging:
		return
	var release := not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if release:
		_finish_drag(get_viewport().get_mouse_position())

func _finish_drag(end_pos: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	if _drag_rect != null:
		_drag_rect.box = Rect2()
		_drag_rect.queue_redraw()
	_select_area(_drag_start, end_pos)

# --- picking --------------------------------------------------------------

func _get_camera() -> Camera3D:
	if camera != null and is_instance_valid(camera):
		return camera
	camera = get_viewport().get_camera_3d()
	return camera

func _ray_hit(screen_pos: Vector2, mask: int = UNIT_LAYER) -> Dictionary:
	var cam := _get_camera()
	if cam == null:
		return {}
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 2000.0
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query)

# The structure a collider belongs to (any team), or null. Walks up from the
# Pick body to its Structure node.
func _structure_from_collider(node: Node) -> Node:
	var current := node
	while current != null:
		if current.is_in_group("structure"):
			return current
		current = current.get_parent()
	return null

func _unit_from_collider(node: Node) -> Node:
	var current := node
	while current != null and not current.is_in_group("unit"):
		current = current.get_parent()
	return current

func _select_area(from: Vector2, to: Vector2) -> void:
	var rect := Rect2(from, Vector2.ZERO).expand(to)
	if rect.size.length() < DRAG_THRESHOLD:
		_select_at(to)
		return
	var cam := _get_camera()
	if cam == null:
		return
	var picked: Array = []
	for unit in get_tree().get_nodes_in_group("unit"):
		if not is_instance_valid(unit) or unit.team != 0:
			continue
		if unit.current_health <= 0:
			continue
		var screen_pos := cam.unproject_position(unit.global_position)
		if rect.has_point(screen_pos):
			picked.append(unit)
	_set_selection(picked)

func _select_at(screen_pos: Vector2) -> void:
	var hit := _ray_hit(screen_pos, UNIT_LAYER)
	var unit := _unit_from_collider(hit.get("collider"))
	if unit != null and unit.team == 0 and unit.current_health > 0:
		_set_selection([unit])
		return
	var structure := _structure_from_collider(hit.get("collider"))
	if structure != null and structure.team == 0:
		select_structure(structure)
		return
	_set_selection([])

# Selects one own structure (click only, no box, no orders). Passing null or a
# freed node clears the selection.
func select_structure(structure: Node) -> void:
	if structure == null or not is_instance_valid(structure):
		_set_selection([])
		return
	selected_units = []
	selected_structure = structure
	_update_rings()
	selection_changed.emit()
	print("Selection: structure %s" % String(structure.name))

func _set_selection(units: Array) -> void:
	selected_structure = null
	selected_units = units
	_update_rings()
	selection_changed.emit()
	var names := PackedStringArray()
	for unit in selected_units:
		names.append(String(unit.name))
	print("Selection: %d unit(s) %s" % [selected_units.size(), ", ".join(names)])

# Public entry point for scripted selection (capture scene, future hotkeys).
func select_units(units: Array) -> void:
	_set_selection(units)

func _update_rings() -> void:
	for ring in _rings:
		if is_instance_valid(ring):
			ring.queue_free()
	_rings.clear()
	if selected_structure != null and is_instance_valid(selected_structure):
		_add_ring(selected_structure, OWN_COLOR, 3.0, 3.4)
	for unit in selected_units:
		if not is_instance_valid(unit):
			continue
		_add_ring(unit, OWN_COLOR if unit.team == 0 else ENEMY_COLOR, 1.45, 1.9)

func _add_ring(owner_node: Node, color: Color, inner: float, outer: float) -> void:
	var ring := MeshInstance3D.new()
	ring.name = "SelectionRing"
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	ring.material_override = mat
	ring.position.y = 0.08
	owner_node.add_child(ring)
	_rings.append(ring)

# --- orders ---------------------------------------------------------------

func _issue_order(screen_pos: Vector2, attack_move: bool) -> void:
	if selected_units.is_empty():
		return
	var hit := _ray_hit(screen_pos, UNIT_LAYER)
	var target_unit: Node = null
	var point := Vector3.ZERO
	# A structure pick is not a destination: the order goes to the ground under
	# the cursor, as it did before structures were clickable.
	if not hit.is_empty() and _structure_from_collider(hit.get("collider")) == null:
		var collided := _unit_from_collider(hit.get("collider"))
		if collided != null and collided.team != 0:
			target_unit = collided
		point = hit.get("position", Vector3.ZERO)
	else:
		var cam := _get_camera()
		if cam != null and cam.has_method("ground_point"):
			var ground = cam.ground_point(screen_pos)
			if ground == null:
				return
			point = ground
		else:
			return

	var moved := 0
	if target_unit != null:
		for unit in selected_units:
			if not is_instance_valid(unit) or unit.current_health <= 0:
				continue
			unit.attack_target = target_unit
			unit.move_to(target_unit.global_position, attack_move)
			moved += 1
	else:
		moved = order_move(point, attack_move)
	var kind := "attack" if target_unit != null else ("attack_move" if attack_move else "move")
	order_issued.emit(kind, point)
	print("Order %s to %d unit(s) at %s" % [kind, moved, str(point)])

# Ground move for the current selection. Public so a scripted order does not
# need a screen ray. Returns how many units received a destination.
func order_move(point: Vector3, attack_move: bool = false) -> int:
	var movers: Array = []
	for unit in selected_units:
		if is_instance_valid(unit) and unit.current_health > 0:
			movers.append(unit)
	if movers.is_empty():
		return 0
	var max_radius := 0.0
	for unit in movers:
		max_radius = maxf(max_radius, unit.contact_radius())
	var points := assign_destinations(movers, spread_destinations(point, movers.size(), max_radius))
	for i in range(movers.size()):
		movers[i].attack_target = null
		movers[i].move_to(points[i], attack_move)
	return movers.size()

# Matches each unit to one of the destinations, filling the lattice from the back
# to the front: the destinations are visited from the deepest one (farthest beyond
# the goal along the approach) to the nearest, and each takes the closest unit still
# without one. The units that are already near take the deep slots and arrive
# first; the ones still coming take the near slots, so nobody squeezes through a
# settled unit, and a unit takes the slot beside its own path instead of crossing
# the group. O(n^2) (a few ms for 200 units; the optimal assignment, tried first,
# costs 330 ms at 200 in GDScript). Returns the points reordered so that
# result[i] belongs to units[i].
static func assign_destinations(units: Array, points: Array) -> Array:
	var n := units.size()
	if n <= 1 or points.size() != n:
		return points
	var centroid := Vector2.ZERO
	var middle := Vector2.ZERO
	var here := PackedVector2Array()
	here.resize(n)
	var spots := PackedVector2Array()
	spots.resize(n)
	for i in range(n):
		here[i] = Vector2(units[i].global_position.x, units[i].global_position.z)
		spots[i] = Vector2(points[i].x, points[i].z)
		centroid += here[i]
		middle += spots[i]
	centroid /= float(n)
	middle /= float(n)
	var approach := middle - centroid
	if approach.length() > 0.001:
		approach = approach.normalized()
	if n <= ASSIGN_EXACT_MAX:
		return _assign_exact(here, spots, points, middle, approach)
	# Destination indices, deepest first (ties by index: deterministic).
	var order: Array = range(n)
	order.sort_custom(func(a, b):
		var da := (spots[a] - middle).dot(approach)
		var db := (spots[b] - middle).dot(approach)
		if absf(da - db) > 0.0001:
			return da > db
		return a < b)
	var taken := PackedByteArray()
	taken.resize(n)
	var result: Array = []
	result.resize(n)
	var slot := PackedInt32Array()
	slot.resize(n)
	for j in order:
		var best := -1
		var best_d := INF
		for i in range(n):
			if taken[i] == 1:
				continue
			var d := here[i].distance_squared_to(spots[j])
			if d < best_d:
				best_d = d
				best = i
		taken[best] = 1
		slot[best] = j
	# 2-opt repair: swap the slots of two units while the swap lowers the total cost
	# (distance walked plus the arrival-order term). It removes the crossings the
	# greedy pass leaves; bounded sweeps keep the cost predictable.
	var near := PackedFloat64Array()
	near.resize(n)
	var depth := PackedFloat64Array()
	depth.resize(n)
	for i in range(n):
		near[i] = (here[i] - middle).length()
		depth[i] = (spots[i] - middle).dot(approach)
	for sweep in range(ASSIGN_SWEEPS):
		var improved := false
		for a in range(n):
			var ja := slot[a]
			for b in range(a + 1, n):
				var jb := slot[b]
				var now := here[a].distance_to(spots[ja]) + here[b].distance_to(spots[jb]) \
					+ ARRIVAL_ORDER_WEIGHT * (near[a] * depth[ja] + near[b] * depth[jb])
				var swapped := here[a].distance_to(spots[jb]) + here[b].distance_to(spots[ja]) \
					+ ARRIVAL_ORDER_WEIGHT * (near[a] * depth[jb] + near[b] * depth[ja])
				if swapped < now - 0.0001:
					slot[a] = jb
					slot[b] = ja
					ja = jb
					improved = true
		if not improved:
			break
	for i in range(n):
		result[i] = points[slot[i]]
	return result

# Optimal assignment (Hungarian method) for small groups: minimal total of distance
# walked plus the arrival-order term. O(n^3): 9 ms at 50 units, 330 ms at 200, hence
# the ASSIGN_EXACT_MAX limit. Same contract as assign_destinations.
static func _assign_exact(here: PackedVector2Array, spots: PackedVector2Array, points: Array, middle: Vector2, approach: Vector2) -> Array:
	var n := here.size()
	# Flat n x n cost matrix, row-major: the distance walked plus the arrival-order
	# term (see ARRIVAL_ORDER_WEIGHT).
	var cost := PackedFloat64Array()
	cost.resize(n * n)
	for i in range(n):
		var near := (here[i] - middle).length()
		var base := i * n
		for j in range(n):
			var depth := (spots[j] - middle).dot(approach)
			cost[base + j] = here[i].distance_to(spots[j]) + ARRIVAL_ORDER_WEIGHT * near * depth
	# Hungarian method with potentials; rows and columns are 1-based (index 0 is the
	# sentinel of the algorithm).
	var u := PackedFloat64Array()
	var v := PackedFloat64Array()
	u.resize(n + 1)
	v.resize(n + 1)
	var matched := PackedInt32Array()  # matched[j] = row assigned to column j
	matched.resize(n + 1)
	var way := PackedInt32Array()
	way.resize(n + 1)
	var minv := PackedFloat64Array()
	minv.resize(n + 1)
	var used := PackedByteArray()
	used.resize(n + 1)
	for i in range(1, n + 1):
		matched[0] = i
		var j0 := 0
		minv.fill(INF)
		used.fill(0)
		while true:
			used[j0] = 1
			var i0 := matched[j0]
			var row_base := (i0 - 1) * n - 1
			var u_i0 := u[i0]
			var delta := INF
			var j1 := 0
			for j in range(1, n + 1):
				if used[j] == 1:
					continue
				var cur := cost[row_base + j] - u_i0 - v[j]
				if cur < minv[j]:
					minv[j] = cur
					way[j] = j0
				if minv[j] < delta:
					delta = minv[j]
					j1 = j
			for j in range(n + 1):
				if used[j] == 1:
					u[matched[j]] += delta
					v[j] -= delta
				else:
					minv[j] -= delta
			j0 = j1
			if matched[j0] == 0:
				break
		while true:
			var j1 := way[j0]
			matched[j0] = matched[j1]
			j0 = j1
			if j0 == 0:
				break
	var result: Array = []
	result.resize(n)
	for j in range(1, n + 1):
		result[matched[j] - 1] = points[j - 1]
	return result

# Spacing of the destination lattice: the separation target between two units of
# the group's largest contact radius. Destinations never sit closer than this, so
# a unit that arrives is not pushed off its spot by its neighbours.
static func group_spread_spacing(max_radius: float) -> float:
	return UnitScript.CONTACT_FACTOR * 2.0 * max_radius

# Radius of the disc that holds `count` destinations on the lattice: the area of
# `count` hex cells plus one spacing for the ragged rim. Never below
# GROUP_SPREAD_RADIUS.
static func group_spread_radius(count: int, max_radius: float) -> float:
	var spacing := group_spread_spacing(max_radius)
	var hex_area: float = 0.866 * spacing * spacing
	return maxf(GROUP_SPREAD_RADIUS, sqrt(float(count) * hex_area / PI) + spacing)

# Distinct destinations around `center`: the `count` points of a hexagonal lattice
# closest to the centre. Hex packing is the densest layout that keeps a minimum
# distance, so every pair is at least group_spread_spacing apart. A group of one
# stands on the point itself.
static func spread_destinations(center: Vector3, count: int, max_radius: float = 0.8) -> Array:
	var points: Array = []
	if count <= 0:
		return points
	if count == 1:
		points.append(center)
		return points
	var spacing := group_spread_spacing(max_radius)
	var rings := int(ceil(group_spread_radius(count, max_radius) / (spacing * 0.866))) + 1
	var cells: Array = []
	for r in range(-rings, rings + 1):
		for q in range(-rings, rings + 1):
			var offset := Vector2(spacing * (float(q) + float(r) * 0.5), spacing * 0.866 * float(r))
			cells.append([offset.length_squared(), atan2(offset.y, offset.x), offset])
	cells.sort_custom(func(a, b):
		if absf(a[0] - b[0]) > 0.0001:
			return a[0] < b[0]
		return a[1] < b[1])
	for i in range(count):
		var offset: Vector2 = cells[i][2]
		points.append(center + Vector3(offset.x, 0.0, offset.y))
	return points

# --- control groups -------------------------------------------------------

func assign_group(slot: int) -> void:
	if slot < 1 or slot > GROUP_SLOTS:
		return
	groups[slot] = selected_units.duplicate()
	print("Group %d assigned (%d unit(s))" % [slot, groups[slot].size()])

func recall_group(slot: int) -> void:
	if slot < 1 or slot > GROUP_SLOTS:
		return
	var alive: Array = []
	for unit in groups.get(slot, []):
		if is_instance_valid(unit) and unit.current_health > 0:
			alive.append(unit)
	groups[slot] = alive
	_set_selection(alive)
