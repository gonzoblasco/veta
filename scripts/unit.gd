extends Node3D

class_name Unit

# Team: 0 = player (Helix), 1 = enemy (Oxido)
@export var team: int = 0

@export var max_health: int = 100
var current_health: int = 0

@export var speed: float = 5.0
@export var damage: int = 10
@export var attack_range: float = 2.0
@export var attack_cooldown: float = 1.0

# explorer / tank / artillery / constructor
@export var unit_type: String = "explorer"
# How far the unit looks for a hostile target on its own.
@export var detect_radius: float = 12.0

var attack_timer: float = 0.0
var move_target: Vector3 = Vector3.ZERO
var has_move_target: bool = false
# An attack-move keeps scanning for targets while it advances; a plain move
# still defends itself but does not chase.
var attack_move: bool = false
var attack_target: Node3D = null
var _scan_timer: float = 0.0
# Blocked-mover bookkeeping (E9): time in the current window, where it started,
# and whether another unit was in contact during it.

# --- navigation / separation (E5) ---------------------------------------
# Units path through the NavigationRegion3D built by scripts/navigation.gd.
# When no navigation node exists (isolated unit tests) they fall back to the
# old straight-line movement.
# Separation target between two units: CONTACT_FACTOR × (r1 + r2), where r is the
# contact radius of each unit type (E9). Penetration is corrected in proportion
# to how far inside that target a unit is, capped per frame. The target (0,90) is
# above the 0,85 criterion measured in tests/run_tests.gd, as a margin against
# the residual of the iterative correction. The margin does not close the case
# of 100 units at one point at the visual radii: see the E9 report.
const CONTACT_FACTOR := 0.9
# Contact radius by type, in metres: the outer half-width of the drawn body (the
# skids or tracks, see _build_visual), so two units side by side meet at 85% of
# their visual contact. Confirmed in docs/capturas/e9-contact-radius.png.
# MAX_CONTACT_RADIUS bounds the neighbour search of the spatial hash.
const CONTACT_RADIUS := {"explorer": 0.8, "tank": 1.42, "artillery": 1.3, "constructor": 1.25}
const MAX_CONTACT_RADIUS := 1.45
# Spatial hash: 2 m cells. Candidates are searched in every cell within reach of
# the largest possible contact distance (see _apply_separation), so a tank pair
# (up to 2.6 m) still finds its neighbours.
const GRID_CELL := 2.0
# Cap the push at a fraction of the unit's own step per frame, so separation
# never teleports a unit and never cancels an approach in one frame. A mover keeps
# the 0.4 cap; a resting unit may yield a full step per frame, the speed at which
# a mover can push into it, so it actually clears the way instead of being
# overrun for seconds.
const SEPARATION_STEP_FRACTION := 0.4
const SEPARATION_YIELD_FRACTION := 1.0
# Spatial hash shared by all units: cell -> {instance_id: unit}, and the cell each
# unit is filed in. A unit files itself when it separates and removes itself on
# leaving the tree, so no per-frame group scan is needed.
static var _grid_cells: Dictionary = {}
static var _grid_cell_of: Dictionary = {}
const ARRIVE_DISTANCE := 0.5
# A chase target that drifted further than this re-paths; a plain move keeps
# its destination and never re-paths per frame.
const REPATH_MIN_DISTANCE := 0.75

var navigation: Node = null
var navigation_agent: NavigationAgent3D = null
# Number of explicit path requests; tests use it to prove that an unchanged
# destination does not re-path.
var path_updates: int = 0
var _nav_destination: Vector3 = Vector3.ZERO
var _has_nav_destination: bool = false

signal died(unit)
# Emitted on every shot that actually lands damage; the audio layer maps it to
# the weapon sound so combat is audible without positional audio.
signal fired(unit)

const TEAM_COLORS = [Color("#D9A21B"), Color("#B04A2A")] # Helix amber, Oxido rust

func _ready() -> void:
    current_health = max_health
    add_to_group("unit")
    add_to_group("team_%d" % team)
    _build_visual()
    _setup_navigation_agent()

func _physics_process(delta: float) -> void:
    if current_health <= 0:
        return
    attack_timer = maxf(attack_timer - delta, 0.0)
    _scan_for_target(delta)
    _update_movement(delta)
    _apply_separation(delta)

func _update_movement(delta: float) -> void:
    if _valid_target():
        var target_pos: Vector3 = attack_target.global_position
        if _flat_distance(target_pos) <= attack_range:
            # In range: hold position and fire when the cooldown allows it.
            has_move_target = false
            if attack_timer <= 0.0 and damage > 0:
                attack_target.take_damage(damage)
                attack_timer = attack_cooldown
                fired.emit(self)
            return
        _step_towards(target_pos, delta)
    elif has_move_target:
        if _flat_distance(move_target) <= ARRIVE_DISTANCE:
            has_move_target = false
            return
        if _step_towards(move_target, delta):
            has_move_target = false

func _valid_target() -> bool:
    return attack_target != null and is_instance_valid(attack_target)

func _scan_for_target(delta: float) -> void:
    if _valid_target():
        var keep := global_position.distance_to(attack_target.global_position) <= detect_radius * 1.5
        if keep:
            return
        attack_target = null
    _scan_timer = maxf(_scan_timer - delta, 0.0)
    if _scan_timer > 0.0:
        return
    _scan_timer = 0.5
    var best: Node3D = null
    var best_dist := detect_radius
    for candidate in get_tree().get_nodes_in_group("team_%d" % (1 - team)):
        if not (candidate is Node3D) or not is_instance_valid(candidate):
            continue
        if not candidate.has_method("take_damage"):
            continue
        var dist: float = global_position.distance_to(candidate.global_position)
        if dist <= best_dist:
            best_dist = dist
            best = candidate
    if best != null:
        attack_target = best

func _setup_navigation_agent() -> void:
    navigation_agent = NavigationAgent3D.new()
    navigation_agent.name = "NavigationAgent"
    navigation_agent.radius = 0.5
    navigation_agent.height = 1.75
    navigation_agent.path_desired_distance = 0.6
    navigation_agent.target_desired_distance = ARRIVE_DISTANCE
    navigation_agent.path_max_distance = 5.0
    # Separation is handled by the units themselves; server avoidance would
    # add its own velocity and fight the RTS move order.
    navigation_agent.avoidance_enabled = false
    add_child(navigation_agent)

func _navigation_node() -> Node:
    if navigation != null and is_instance_valid(navigation) and _is_navigation_live(navigation):
        return navigation
    navigation = null
    for node in get_tree().get_nodes_in_group("navigation"):
        if is_instance_valid(node) and _is_navigation_live(node):
            navigation = node
            return node
    return null

# A navigation region inside a scene that is being torn down (queue_free on an
# ancestor) is not a valid fallback; its children are not marked individually.
func _is_navigation_live(node: Node) -> bool:
    var current: Node = node
    while current != null:
        if current.is_queued_for_deletion():
            return false
        current = current.get_parent()
    return true

# Nearest navigable point, or the raw point when the slice has no navmesh.
func resolve_destination(point: Vector3) -> Vector3:
    var nav := _navigation_node()
    if nav != null and nav.has_method("clamp_point"):
        return nav.clamp_point(point)
    return Vector3(point.x, 0.0, point.z)

func _flat_distance(point: Vector3) -> float:
    return Vector2(point.x - global_position.x, point.z - global_position.z).length()

func _flat_distance_between(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x - b.x, a.z - b.z).length()

# Sets the agent destination only when it actually changed. `force` is for an
# explicit order; a moving chase target re-paths once it drifts far enough.
func _request_path(dest: Vector3, force: bool = false) -> void:
    if navigation_agent == null:
        return
    if not force and _has_nav_destination and _flat_distance_between(dest, _nav_destination) < REPATH_MIN_DISTANCE:
        return
    _nav_destination = dest
    _has_nav_destination = true
    navigation_agent.target_position = dest
    path_updates += 1

# Moves one step towards `dest`, following the agent's next path point. Returns
# true when the destination is reached.
func _step_towards(dest: Vector3, delta: float) -> bool:
    var remaining := _flat_distance(dest)
    if remaining <= ARRIVE_DISTANCE:
        return true

    var nav := _navigation_node()
    if nav == null or navigation_agent == null:
        _move_direct(dest, remaining, delta)
        return false
    if not nav.is_map_ready():
        # A navmesh exists but the server has not synchronized yet: hold for a
        # tick instead of walking a straight line that might cross the pit.
        return false

    _request_path(dest)
    var next_point := navigation_agent.get_next_path_position()
    var dir := next_point - global_position
    dir.y = 0.0
    if dir.length() < 0.05:
        # The path query resolves one server tick after the order, and at a
        # consumed waypoint the agent reports its own position: hold instead
        # of aiming straight at `dest`, which could cut through the pit.
        return false
    global_position += dir.normalized() * minf(speed * delta, remaining)
    return false

func _move_direct(dest: Vector3, remaining: float, delta: float) -> void:
    var dir := dest - global_position
    dir.y = 0.0
    if dir.length() < 0.01:
        return
    global_position += dir.normalized() * minf(speed * delta, remaining)

func contact_radius() -> float:
    return float(CONTACT_RADIUS.get(unit_type, 0.5))

func _exit_tree() -> void:
    _grid_remove()

func _grid_cell_at(point: Vector3) -> Vector2i:
    return Vector2i(floori(point.x / GRID_CELL), floori(point.z / GRID_CELL))

# Files the unit under its current cell. Only moves the entry when the unit has
# crossed into another cell.
func _grid_place() -> void:
    var id := get_instance_id()
    var cell := _grid_cell_at(global_position)
    if _grid_cell_of.get(id) == cell:
        return
    _grid_remove()
    _grid_cell_of[id] = cell
    if not _grid_cells.has(cell):
        _grid_cells[cell] = {}
    _grid_cells[cell][id] = self

func _grid_remove() -> void:
    var id := get_instance_id()
    if not _grid_cell_of.has(id):
        return
    var cell: Vector2i = _grid_cell_of[id]
    _grid_cell_of.erase(id)
    if _grid_cells.has(cell):
        _grid_cells[cell].erase(id)
        if _grid_cells[cell].is_empty():
            _grid_cells.erase(cell)

# A unit firing from its attack range holds its spot: separation neither moves it
# nor lets it be pushed out of range.
func _is_holding_fire() -> bool:
    return _valid_target() and _flat_distance(attack_target.global_position) <= attack_range

# A unit is moving when it has a move order or is chasing a target out of range.
func _is_moving() -> bool:
    return has_move_target or (_valid_target() and not _is_holding_fire())

# How much of a pair's correction falls on this unit (the other unit takes the
# rest). A firing unit takes none, so the other one gives way entirely. Between
# two movers, or two resting units, they split evenly. A resting unit gives way
# to a mover; a mover is not pushed by a resting one.
func _separation_share(other: Unit) -> float:
    if other._is_holding_fire():
        return 1.0
    var mine := _is_moving()
    var theirs := other._is_moving()
    if mine == theirs:
        return 0.5
    return 0.0 if mine else 1.0

# Keeps every pair of units at least CONTACT_FACTOR × (r1 + r2) apart. The
# correction is proportional to the penetration, capped per frame; the candidates
# come from the spatial hash (own cell plus neighbours), not from a group scan.
func _apply_separation(delta: float) -> void:
    _grid_place()
    if _is_holding_fire():
        return
    var my_radius := contact_radius()
    var my_id := get_instance_id()
    var here := _grid_cell_at(global_position)
    var push := Vector3.ZERO
    # Cells within reach of the largest contact this unit can have.
    var reach := ceili(CONTACT_FACTOR * (my_radius + MAX_CONTACT_RADIUS) / GRID_CELL)
    for dx in range(-reach, reach + 1):
        for dz in range(-reach, reach + 1):
            var members = _grid_cells.get(Vector2i(here.x + dx, here.y + dz))
            if members == null:
                continue
            for other_id in members.keys():
                var other = members[other_id]
                if not is_instance_valid(other):
                    members.erase(other_id)
                    continue
                if other == self or other.current_health <= 0:
                    continue
                var offset: Vector3 = global_position - other.global_position
                offset.y = 0.0
                var distance := offset.length()
                var limit: float = CONTACT_FACTOR * (my_radius + other.contact_radius())
                if distance >= limit:
                    continue
                if distance < 0.01:
                    # Coincident units pick opposed directions from their ids, so
                    # the pair always splits instead of moving as one.
                    offset = Vector3(1, 0, 0) if my_id < other_id else Vector3(-1, 0, 0)
                    distance = 0.01
                var share := _separation_share(other)
                if share <= 0.0:
                    continue
                push += offset.normalized() * ((limit - distance) * share)
    if push.length_squared() < 0.000001:
        return
    var fraction := SEPARATION_STEP_FRACTION if _is_moving() else SEPARATION_YIELD_FRACTION
    var max_step := speed * delta * fraction
    if push.length() > max_step:
        push = push.normalized() * max_step
    global_position += Vector3(push.x, 0.0, push.z)

func move_to(target_pos: Vector3, p_attack_move: bool = false) -> void:
    # Invalid destinations (inside the pit, outside the map) are corrected to
    # the nearest navigable point before the order is stored.
    move_target = resolve_destination(target_pos)
    has_move_target = true
    attack_move = p_attack_move
    _request_path(move_target, true)

func take_damage(amount: int) -> void:
    if current_health <= 0:
        return
    current_health = maxi(current_health - amount, 0)
    if current_health <= 0:
        die()

func die() -> void:
    if current_health > 0:
        current_health = 0
    died.emit(self)
    queue_free()

func _build_visual() -> void:
    var body_color: Color = TEAM_COLORS[team % TEAM_COLORS.size()]
    var dark := Color("#26241F")
    var trim := Color("#E9E3D6") if team == 0 else Color("#C9B79A")
    var iron := Color("#4A443A")
    var size := Vector3(1.9, 1.1, 2.2)

    match unit_type:
        "tank":
            size = Vector3(2.9, 1.6, 3.2)
            _add_box("Hull", Vector3(2.2, 0.75, 3.0), Vector3(0, 0.72, 0), body_color)
            _add_box("TrackL", Vector3(0.55, 0.5, 3.1), Vector3(-1.15, 0.32, 0), dark)
            _add_box("TrackR", Vector3(0.55, 0.5, 3.1), Vector3(1.15, 0.32, 0), dark)
            _add_box("Glacis", Vector3(1.9, 0.45, 0.8), Vector3(0, 1.05, -1.0), body_color)
            _add_box("Turret", Vector3(1.7, 0.55, 1.6), Vector3(0, 1.3, 0.2), body_color)
            _add_box("Barrel", Vector3(0.22, 0.22, 1.9), Vector3(0, 1.35, -1.35), iron)
            _add_box("Stripe", Vector3(2.24, 0.1, 0.4), Vector3(0, 1.12, 1.0), trim)
            _add_box("Exhaust", Vector3(0.2, 0.55, 0.2), Vector3(-0.8, 1.6, 0.9), iron)
        "artillery":
            size = Vector3(2.4, 1.7, 3.4)
            _add_box("Hull", Vector3(2.0, 0.65, 2.6), Vector3(0, 0.62, 0), body_color)
            _add_box("TrackL", Vector3(0.5, 0.45, 2.7), Vector3(-1.05, 0.28, 0), dark)
            _add_box("TrackR", Vector3(0.5, 0.45, 2.7), Vector3(1.05, 0.28, 0), dark)
            _add_box("Mount", Vector3(1.2, 0.4, 1.2), Vector3(0, 1.05, 0.1), iron)
            _add_box("Barrel", Vector3(0.24, 0.24, 3.5), Vector3(0, 1.55, -0.5), body_color, Vector3(-18, 0, 0))
            _add_cylinder("Recoil", 0.26, 0.8, Vector3(0, 1.32, 0.6), iron, Vector3(90, 0, 0), 8)
            _add_box("StabilizerL", Vector3(0.16, 0.16, 1.3), Vector3(-1.05, 0.8, 1.1), trim, Vector3(10, 0, 40))
            _add_box("StabilizerR", Vector3(0.16, 0.16, 1.3), Vector3(1.05, 0.8, 1.1), trim, Vector3(10, 0, -40))
            _add_box("Stripe", Vector3(2.05, 0.1, 0.35), Vector3(0, 0.98, 0.95), trim)
        "constructor":
            size = Vector3(2.2, 2.0, 2.6)
            _add_box("Hull", Vector3(1.9, 0.7, 2.4), Vector3(0, 0.65, 0), body_color)
            _add_box("TrackL", Vector3(0.5, 0.45, 2.5), Vector3(-1.0, 0.3, 0), dark)
            _add_box("TrackR", Vector3(0.5, 0.45, 2.5), Vector3(1.0, 0.3, 0), dark)
            _add_box("Cab", Vector3(0.95, 0.8, 0.95), Vector3(0.45, 1.35, -0.5), body_color)
            _add_box("Window", Vector3(0.6, 0.35, 0.06), Vector3(0.45, 1.45, -1.0), dark)
            _add_cylinder("CraneBase", 0.42, 0.35, Vector3(-0.35, 1.15, 0.55), iron, Vector3.ZERO, 8)
            _add_box("CraneArm", Vector3(0.2, 0.2, 2.8), Vector3(-0.35, 1.95, 0.85), body_color, Vector3(-42, 0, 0))
            _add_box("Hook", Vector3(0.26, 0.5, 0.26), Vector3(-0.35, 2.75, -0.4), trim)
            _add_box("Counterweight", Vector3(0.7, 0.5, 0.55), Vector3(-0.35, 1.25, 1.45), dark)
            _add_box("Stripe", Vector3(1.95, 0.1, 0.35), Vector3(0, 1.02, -0.85), trim)
        _:
            size = Vector3(1.9, 1.1, 2.2)
            var wedge := PrismMesh.new()
            wedge.size = Vector3(1.5, 0.7, 2.0)
            var hull := MeshInstance3D.new()
            hull.name = "Hull"
            hull.mesh = wedge
            hull.material_override = _make_material(body_color)
            hull.position = Vector3(0, 0.35, 0)
            add_child(hull)
            _add_box("SkidL", Vector3(0.3, 0.22, 2.1), Vector3(-0.65, 0.13, 0), dark)
            _add_box("SkidR", Vector3(0.3, 0.22, 2.1), Vector3(0.65, 0.13, 0), dark)
            _add_box("Nose", Vector3(0.9, 0.14, 0.25), Vector3(0, 0.45, -0.95), trim)
            _add_box("Antenna", Vector3(0.05, 0.9, 0.05), Vector3(0.55, 0.95, 0.6), iron)

    # Collision so the RTS cursor can pick the unit.
    var pick := StaticBody3D.new()
    pick.name = "Pick"
    pick.collision_layer = 1
    pick.collision_mask = 0
    var shape := CollisionShape3D.new()
    shape.name = "Shape"
    var box_shape := BoxShape3D.new()
    box_shape.size = size
    shape.shape = box_shape
    shape.position.y = size.y * 0.5
    pick.add_child(shape)
    add_child(pick)

func _make_material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 1.0
    mat.metallic = 0.0
    return mat

func _add_box(node_name: String, box_size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = box_size
    part.mesh = mesh
    part.material_override = _make_material(color)
    part.position = pos
    part.rotation_degrees = rot_deg
    add_child(part)
    return part

func _add_cylinder(node_name: String, radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, segments: int = 10) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = segments
    part.mesh = mesh
    part.material_override = _make_material(color)
    part.position = pos
    part.rotation_degrees = rot_deg
    add_child(part)
    return part
