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
# A group order spreads its destinations inside this radius so units do not
# stack on one point.
const GROUP_SPREAD_RADIUS := 1.5
const GOLDEN_ANGLE := 2.399963229728653
const OWN_COLOR := Color("#D9A21B")
const ENEMY_COLOR := Color("#D9432F")

var selected_units: Array = []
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

func _ray_hit(screen_pos: Vector2) -> Dictionary:
	var cam := _get_camera()
	if cam == null:
		return {}
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 2000.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(query)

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
	var hit := _ray_hit(screen_pos)
	if hit.is_empty():
		_set_selection([])
		return
	var unit := _unit_from_collider(hit.get("collider"))
	if unit != null and unit.team == 0 and unit.current_health > 0:
		_set_selection([unit])
	else:
		_set_selection([])

func _set_selection(units: Array) -> void:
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
	for unit in selected_units:
		if not is_instance_valid(unit):
			continue
		var ring := MeshInstance3D.new()
		ring.name = "SelectionRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 1.45
		torus.outer_radius = 1.9
		torus.rings = 24
		torus.ring_segments = 6
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = OWN_COLOR if unit.team == 0 else ENEMY_COLOR
		ring.material_override = mat
		ring.position.y = 0.08
		unit.add_child(ring)
		_rings.append(ring)

# --- orders ---------------------------------------------------------------

func _issue_order(screen_pos: Vector2, attack_move: bool) -> void:
	if selected_units.is_empty():
		return
	var hit := _ray_hit(screen_pos)
	var target_unit: Node = null
	var point := Vector3.ZERO
	if not hit.is_empty():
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
	var points := spread_destinations(point, movers.size())
	for i in range(movers.size()):
		movers[i].attack_target = null
		movers[i].move_to(points[i], attack_move)
	return movers.size()

# Distinct destinations around `center`, all within GROUP_SPREAD_RADIUS. The
# golden angle keeps consecutive slots from lining up, and the radius grows as
# sqrt(i/n) so the group fills the disc instead of piling on the rim.
static func spread_destinations(center: Vector3, count: int) -> Array:
	var points: Array = []
	if count <= 0:
		return points
	if count == 1:
		points.append(center)
		return points
	for i in range(count):
		var angle := float(i) * GOLDEN_ANGLE
		var radius := GROUP_SPREAD_RADIUS * sqrt((float(i) + 0.5) / float(count))
		points.append(center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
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
