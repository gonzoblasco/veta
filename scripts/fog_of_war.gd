extends Node3D

class_name FogOfWar

# Fog of war for the E4 slice.
#
# A 64x64 grid over the 120x120 m map (1.875 m per cell). Every cell is in one
# of three states: unexplored, explored (seen once, not currently watched) or
# visible. Vision is recomputed at 5 Hz from the player's units and structures;
# the overlay is one plane drawn over the terrain and under the HUD, fed by a
# 64x64 level mask and rendered by `fog_of_war.gdshader`, which smooths each
# cell edge into a fog front and tints unexplored vs explored ground.
#
# Enemy nodes are hidden (and made unpickable) when their cell is not visible,
# so the enemy base stays a rumour until something drives into it.

const GRID := 64
const MAP_SIZE := 120.0
# The overlay covers the visual apron too, so the map edge never shows a bright
# unfogged frame; the 64x64 texture is clamped outwards past the playable area.
const GROUND_SIZE := 300.0
const CELL_SIZE := 120.0 / 64.0 # 1.875 m
const HALF := MAP_SIZE * 0.5
const UPDATE_HZ := 5.0

const UNEXPLORED := 0
const EXPLORED := 1
const VISIBLE := 2

# Per-cell level written into the mask texture. The shader maps these to the
# veil: 0 clear, 0.62 explored slate, 1.0 unexplored near-black.
const LEVEL_VISIBLE := 0.0
const LEVEL_EXPLORED := 0.62
const LEVEL_UNEXPLORED := 1.0

# Overlay opacity in the linear space the 3D compositor blends in. The E4
# contract asks for a veil at 0.78 / 0.38 in sRGB terms; measured on screen
# those values leave ~51% / ~80% of the terrain luminance, which is why the
# first pass read as tinted ground. These tuned values give the three states
# real separation: near-black, slate veil, clear.
const ALPHA_UNEXPLORED := 0.995
const ALPHA_EXPLORED := 0.92

# Two cool basalt tones instead of one black: the unexplored cell is nearly
# opaque, so its colour is what the eye reads; the explored veil is lighter and
# cooler, and the shader blends between them with the veil depth.
const COLOR_UNEXPLORED := Color("#101216")
const COLOR_EXPLORED := Color("#303845")

const FOG_SHADER = preload("res://scripts/fog_of_war.gdshader")

# Vision radii in metres, straight from the E4 contract.
const UNIT_VISION := {
	"explorer": 18.0,
	"tank": 12.0,
	"artillery": 12.0,
	"constructor": 12.0,
}
const UNIT_VISION_DEFAULT := 12.0
const STRUCTURE_VISION := 15.0
const FORGE_VISION := 22.0

# Team the fog belongs to. Only this team's nodes reveal cells.
var own_team: int = 0
var enabled: bool = true

# Monotonic: a cell that was ever seen stays explored.
var _explored := PackedByteArray()
# Recomputed from scratch on every pass.
var _visible := PackedByteArray()

var _timer: float = 0.0
var _image: Image = null
var _texture: ImageTexture = null
var _overlay: MeshInstance3D = null

func _ready() -> void:
	_ensure_grid()
	_build_overlay()
	refresh_texture()

func _process(delta: float) -> void:
	if not enabled:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0 / UPDATE_HZ
	force_update()

func _ensure_grid() -> void:
	var cells := GRID * GRID
	if _explored.size() != cells:
		_explored.resize(cells)
		_explored.fill(UNEXPLORED)
	if _visible.size() != cells:
		_visible.resize(cells)
		_visible.fill(0)

# --- grid math ------------------------------------------------------------

func cell_coord(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor((world_pos.x + HALF) / CELL_SIZE)),
		int(floor((world_pos.z + HALF) / CELL_SIZE)))

func cell_index(world_pos: Vector3) -> int:
	var coord := cell_coord(world_pos)
	if coord.x < 0 or coord.y < 0 or coord.x >= GRID or coord.y >= GRID:
		return -1
	return coord.y * GRID + coord.x

func cell_center(coord: Vector2i) -> Vector3:
	return Vector3(
		-HALF + (float(coord.x) + 0.5) * CELL_SIZE,
		0.0,
		-HALF + (float(coord.y) + 0.5) * CELL_SIZE)

func state_at_index(index: int) -> int:
	if index < 0 or index >= _explored.size():
		return UNEXPLORED
	if _visible[index] == 1:
		return VISIBLE
	if _explored[index] == 1:
		return EXPLORED
	return UNEXPLORED

func state_at(world_pos: Vector3) -> int:
	return state_at_index(cell_index(world_pos))

func is_visible_at(world_pos: Vector3) -> bool:
	return state_at(world_pos) == VISIBLE

func is_explored_at(world_pos: Vector3) -> bool:
	return state_at(world_pos) != UNEXPLORED

func visible_cell_count() -> int:
	var total := 0
	for i in range(_visible.size()):
		if _visible[i] == 1:
			total += 1
	return total

func explored_cell_count() -> int:
	var total := 0
	for i in range(_explored.size()):
		if _explored[i] == 1:
			total += 1
	return total

# --- vision ---------------------------------------------------------------

func vision_radius_for_unit(unit: Node) -> float:
	if unit == null:
		return UNIT_VISION_DEFAULT
	var type_name := String(unit.get("unit_type")) if unit.get("unit_type") != null else ""
	return float(UNIT_VISION.get(type_name, UNIT_VISION_DEFAULT))

func vision_radius_for_structure(structure: Node) -> float:
	if structure == null:
		return STRUCTURE_VISION
	if structure.has_method("is_forge") and structure.is_forge():
		return FORGE_VISION
	return STRUCTURE_VISION

# Recomputes the visible set. Public so tests can exercise the grid without a
# running tree; `force_update` is the in-game entry point.
func update_vision(units: Array, structures: Array, team: int = 0) -> void:
	_ensure_grid()
	_visible.fill(0)
	for unit in units:
		if not is_instance_valid(unit) or not (unit is Node3D):
			continue
		if int(unit.get("team")) != team:
			continue
		var health = unit.get("current_health")
		if health != null and int(health) <= 0:
			continue
		_reveal(unit.global_position, vision_radius_for_unit(unit))
	for structure in structures:
		if not is_instance_valid(structure) or not (structure is Node3D):
			continue
		if int(structure.get("team")) != team:
			continue
		_reveal(structure.global_position, vision_radius_for_structure(structure))
	refresh_texture()

func _reveal(center: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	var coord := cell_coord(center)
	var span := int(ceil(radius / CELL_SIZE))
	var radius_sq := radius * radius
	for gz in range(coord.y - span, coord.y + span + 1):
		if gz < 0 or gz >= GRID:
			continue
		for gx in range(coord.x - span, coord.x + span + 1):
			if gx < 0 or gx >= GRID:
				continue
			var point := cell_center(Vector2i(gx, gz))
			var dx := point.x - center.x
			var dz := point.z - center.z
			if dx * dx + dz * dz > radius_sq:
				continue
			var index := gz * GRID + gx
			_visible[index] = 1
			_explored[index] = 1

# --- live pass (5 Hz) -----------------------------------------------------

func force_update() -> void:
	if not is_inside_tree():
		return
	var units := _collect("unit")
	var structures := _collect("structure")
	structures.append_array(_collect("forge"))
	update_vision(units, structures, own_team)
	_apply_enemy_visibility(units)
	_apply_enemy_visibility(structures)

func _collect(group: String) -> Array:
	var found: Array = []
	# Only nodes inside this fog's own world: a second scene instance (tests,
	# future split screen) must not be revealed or hidden by this one.
	var scope := get_parent()
	for node in get_tree().get_nodes_in_group(group):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if scope != null and not scope.is_ancestor_of(node):
			continue
		found.append(node)
	return found

func _apply_enemy_visibility(nodes: Array) -> void:
	for node in nodes:
		if not is_instance_valid(node):
			continue
		var team := int(node.get("team"))
		var want := true
		if team != own_team:
			want = is_visible_at(node.global_position)
		if node.visible != want:
			node.visible = want
		# A hidden enemy must not be clickable either: the pick body is the
		# only thing the cursor ray can hit.
		var pick = node.get_node_or_null("Pick")
		if pick is StaticBody3D:
			pick.collision_layer = 1 if want else 0

# --- overlay --------------------------------------------------------------

func _build_overlay() -> void:
	_ensure_grid()
	_image = Image.create(GRID, GRID, false, Image.FORMAT_RGBA8)
	_image.fill(Color(1, 1, 1, LEVEL_UNEXPLORED))
	_texture = ImageTexture.create_from_image(_image)

	var material := ShaderMaterial.new()
	material.shader = FOG_SHADER
	material.set_shader_parameter("fog_mask", _texture)
	material.set_shader_parameter("unexplored_color", COLOR_UNEXPLORED)
	material.set_shader_parameter("explored_color", COLOR_EXPLORED)
	material.set_shader_parameter("alpha_explored", ALPHA_EXPLORED)
	material.set_shader_parameter("alpha_unexplored", ALPHA_UNEXPLORED)
	material.set_shader_parameter("map_size", MAP_SIZE)

	_overlay = MeshInstance3D.new()
	_overlay.name = "FogOverlay"
	var plane := PlaneMesh.new()
	# The plane covers the visual apron: outside the map the shader clamps to
	# the border cell, so the apron stays fogged instead of glowing.
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	_overlay.mesh = plane
	_overlay.material_override = material
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.position = Vector3(0, 0.06, 0)
	add_child(_overlay)

func refresh_texture() -> void:
	if _image == null or _texture == null:
		return
	for gy in range(GRID):
		for gx in range(GRID):
			var level := _level_for_state(state_at_index(gy * GRID + gx))
			_image.set_pixel(gx, gy, Color(1, 1, 1, level))
	_texture.update(_image)

func _level_for_state(state: int) -> float:
	match state:
		VISIBLE:
			return LEVEL_VISIBLE
		EXPLORED:
			return LEVEL_EXPLORED
		_:
			return LEVEL_UNEXPLORED

func overlay_texture() -> ImageTexture:
	return _texture
