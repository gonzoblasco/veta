extends Node3D

class_name SelectionManager

var selected_units: Array = []
var selection_box: Control = null

func _input(event):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
            _select_at(event.position)
        elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
            _issue_move(event.position)
    elif event is InputEventMouseMotion:
        # Handle selection box (omitted for brevity)
        pass

func _select_at(screen_pos: Vector2):
    var camera = get_viewport().get_camera_3d()
    var from = camera.project_ray_origin(screen_pos)
    var to = from + camera.project_ray_normal(screen_pos) * 1000
    var space_state = get_world_3d().direct_space_state
    var result = space_state.intersect_ray(from, to, [], 0xFFFFFFFF, true, true)
    if result:
        var node = result.collider
        if node and node.is_in_group("unit"):
            selected_units.clear()
            selected_units.append(node)
            print("Selected unit: ", node.name)

func _issue_move(screen_pos: Vector2):
    if selected_units.empty():
        return
    var camera = get_viewport().get_camera_3d()
    var from = camera.project_ray_origin(screen_pos)
    var to = from + camera.project_ray_normal(screen_pos) * 1000
    var space_state = get_world_3d().direct_space_state
    var result = space_state.intersect_ray(from, to, [], 0xFFFFFFFF, true, true)
    if result:
        var target_pos = result.position
        for unit in selected_units:
            unit.move_to(target_pos)
            print("Issued move to ", target_pos, " for ", unit.name)
