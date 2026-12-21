extends Node3D

class_name SelectionManager

# RTS selection: click a unit, drag a box to select several player units and
# right-click to issue a move order to the selected squad.

signal selection_changed

var selected_units: Array = []
var camera: Camera3D = null
var drag_threshold: float = 8.0

var _drag_start: Vector2 = Vector2.ZERO
var _dragging: bool = false

func _ready() -> void:
    if camera == null:
        camera = get_viewport().get_camera_3d()

func _input(event):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                _drag_start = event.position
                _dragging = true
            elif _dragging:
                _dragging = false
                _select_area(_drag_start, event.position)
        elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
            _issue_move(event.position)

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

func _select_area(from: Vector2, to: Vector2) -> void:
    var rect := Rect2(from, Vector2.ZERO).expand(to)
    if rect.size.length() < drag_threshold:
        _select_at(to)
        return

    var cam := _get_camera()
    if cam == null:
        return
    var picked: Array = []
    for unit in get_tree().get_nodes_in_group("unit"):
        if unit.team != 0:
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
    var node = hit.get("collider")
    while node != null and not node.is_in_group("unit"):
        node = node.get_parent()
    if node != null and node.team == 0:
        _set_selection([node])
    else:
        _set_selection([])

func _set_selection(units: Array) -> void:
    selected_units = units
    selection_changed.emit()
    if selected_units.is_empty():
        print("Selection cleared")
    else:
        var names := PackedStringArray()
        for unit in selected_units:
            names.append(String(unit.name))
        print("Selected %d unit(s): %s" % [selected_units.size(), ", ".join(names)])

func _issue_move(screen_pos: Vector2) -> void:
    if selected_units.is_empty():
        return
    var hit := _ray_hit(screen_pos)
    if hit.is_empty():
        return
    var target_pos: Vector3 = hit.get("position", Vector3.ZERO)
    for unit in selected_units:
        if is_instance_valid(unit):
            unit.attack_target = null
            unit.move_to(target_pos)
