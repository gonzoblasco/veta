extends Camera3D

class_name RTSCamera

# RTS camera for the E3 slice.
# Fixed tactical pitch (52 deg) and 45 deg yaw: the camera never orbits freely,
# never follows a unit and never becomes a hero camera.
# Pan: WASD / arrow keys and screen-edge pan. Zoom: mouse wheel, clamped to
# 25-90 m of vertical height above the focus point. Focus is clamped to the
# map limits so the player cannot lose the battlefield off-screen.
# Yaw turns in 90 deg steps (Q / E) per the graphic brief.

const PITCH_DEG := 52.0
const YAW_DEG := 45.0
const MIN_HEIGHT := 25.0
const MAX_HEIGHT := 90.0
const ZOOM_STEP := 5.0
const PAN_REFERENCE_HEIGHT := 60.0
const PAN_SPEED := 38.0
const EDGE_MARGIN := 16.0
const YAW_STEP := 90.0
const GROUND_Y := 0.0

@export var map_limit: float = 56.0
@export var edge_pan_enabled: bool = true

var input_enabled: bool = true
var focus: Vector3 = Vector3.ZERO
var pitch_deg: float = PITCH_DEG
var yaw_deg: float = YAW_DEG

var _height: float = 62.0

var height: float:
	get:
		return _height
	set(value):
		_height = clampf(value, MIN_HEIGHT, MAX_HEIGHT)
		if is_inside_tree():
			apply_view()

func _ready() -> void:
	fov = 35.0
	near = 0.5
	far = 500.0
	# There is no mouse to read in a headless run; edge pan would drift.
	if DisplayServer.get_name() == "headless":
		edge_pan_enabled = false
	apply_view()

# --- view -----------------------------------------------------------------

func apply_view() -> void:
	var pitch := deg_to_rad(pitch_deg)
	var yaw := deg_to_rad(yaw_deg)
	# Distance along the view ray that puts the camera `height` metres above
	# the focus plane. height = distance * sin(pitch).
	var distance := height / sin(pitch)
	var offset := Vector3(
		sin(yaw) * cos(pitch),
		sin(pitch),
		cos(yaw) * cos(pitch)
	) * distance
	global_position = focus + offset
	look_at(focus, Vector3.UP)

func set_focus(point: Vector3) -> void:
	focus = Vector3(
		clampf(point.x, -map_limit, map_limit),
		0.0,
		clampf(point.z, -map_limit, map_limit)
	)
	if is_inside_tree():
		apply_view()

func pan_world(amount: Vector2) -> void:
	# amount.x = strafe right, amount.y = push forward (away from camera).
	var yaw := deg_to_rad(yaw_deg)
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	set_focus(focus + right * amount.x + forward * amount.y)

func zoom_by(steps: float) -> void:
	# Positive steps zoom in (lower), negative zoom out (higher).
	height = height - steps * ZOOM_STEP

func rotate_steps(direction: int) -> void:
	yaw_deg = fposmod(yaw_deg + YAW_STEP * float(direction), 360.0)
	if is_inside_tree():
		apply_view()

# Ray/ground intersection used by selection and building placement.
# Returns Vector3 or null.
func ground_point(screen_pos: Vector2) -> Variant:
	var from := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	if absf(dir.y) < 0.00001:
		return null
	var t: float = (GROUND_Y - from.y) / dir.y
	if t < 0.0:
		return null
	return from + dir * t

# --- input ----------------------------------------------------------------

func _process(delta: float) -> void:
	if not input_enabled:
		return
	var axis := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		axis.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		axis.y -= 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		axis.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		axis.x += 1.0

	if edge_pan_enabled and axis == Vector2.ZERO and DisplayServer.window_is_focused():
		var mouse_pos := get_viewport().get_mouse_position()
		var view_size := get_viewport().get_visible_rect().size
		if mouse_pos.x >= 0.0 and mouse_pos.x <= EDGE_MARGIN:
			axis.x -= 1.0
		elif mouse_pos.x >= view_size.x - EDGE_MARGIN and mouse_pos.x <= view_size.x:
			axis.x += 1.0
		if mouse_pos.y >= 0.0 and mouse_pos.y <= EDGE_MARGIN:
			axis.y += 1.0
		elif mouse_pos.y >= view_size.y - EDGE_MARGIN and mouse_pos.y <= view_size.y:
			axis.y -= 1.0

	if axis == Vector2.ZERO:
		return
	var speed := PAN_SPEED * (height / PAN_REFERENCE_HEIGHT)
	pan_world(axis.normalized() * speed * delta)

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(-1.0)
			get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_Q:
		rotate_steps(-1)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_E:
		rotate_steps(1)
		get_viewport().set_input_as_handled()
