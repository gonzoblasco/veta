extends Node3D

class_name FogOfWar

# Fog of war for the E4 slice.
#
# A 64x64 grid over the 120x120 m map (1.875 m per cell). Every cell is in one
# of three states: unexplored, explored (seen once, not currently watched) or
# visible. Vision is recomputed at 5 Hz from the player's units and structures;
# the overlay is a single textured plane whose per-texel alpha follows the grid,
# drawn over the terrain and under the HUD.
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

# Contract values from the E4 slice: black overlay at 0.78 (unexplored) and
# 0.38 (explored). The 3D compositor blends in linear space, where alpha 0.78
# still leaves 51% of the sRGB luminance on screen; `_linear_alpha` converts
# the contract value to the linear alpha that actually produces 22% / 62% on
# screen, which is what the slice is asking for.
const ALPHA_UNEXPLORED := 0.78
const ALPHA_EXPLORED := 0.38
const BLEND_GAMMA := 2.2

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
	_image.fill(Color(0, 0, 0, _linear_alpha(ALPHA_UNEXPLORED)))
	_texture = ImageTexture.create_from_image(_image)

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# White albedo: the texture supplies pure black plus the per-cell alpha.
	material.albedo_color = Color(1, 1, 1, 1)
	material.albedo_texture = _texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The fog is a screen-space fact, not a volume: it must cover the derrick
	# in an unexplored cell instead of being sliced by it.
	material.no_depth_test = true
	material.disable_receive_shadows = true

	_overlay = MeshInstance3D.new()
	_overlay.name = "FogOverlay"
	var plane := PlaneMesh.new()
	plane.size = Vector2(MAP_SIZE, MAP_SIZE)
	_overlay.mesh = plane
	_overlay.material_override = material
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.position = Vector3(0, 0.06, 0)
	add_child(_overlay)

	_build_apron()

# The playable map is 120 m inside a 300 m visual apron. Without this frame the
# fog would stop at the map edge and the apron would read as a bright, fully
# known ring around a dark battlefield.
func _build_apron() -> void:
	var alpha := _linear_alpha(ALPHA_UNEXPLORED)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0, 0, 0, alpha)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true

	var strips := [
		{"size": Vector2(GROUND_SIZE, (GROUND_SIZE - MAP_SIZE) * 0.5), "center": Vector2(0, -(HALF + (GROUND_SIZE - MAP_SIZE) * 0.25))},
		{"size": Vector2(GROUND_SIZE, (GROUND_SIZE - MAP_SIZE) * 0.5), "center": Vector2(0, HALF + (GROUND_SIZE - MAP_SIZE) * 0.25)},
		{"size": Vector2((GROUND_SIZE - MAP_SIZE) * 0.5, MAP_SIZE), "center": Vector2(-(HALF + (GROUND_SIZE - MAP_SIZE) * 0.25), 0)},
		{"size": Vector2((GROUND_SIZE - MAP_SIZE) * 0.5, MAP_SIZE), "center": Vector2(HALF + (GROUND_SIZE - MAP_SIZE) * 0.25, 0)},
	]
	for strip in strips:
		var quad := MeshInstance3D.new()
		quad.name = "FogApron"
		var plane := PlaneMesh.new()
		plane.size = strip["size"]
		quad.mesh = plane
		quad.material_override = material
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var center: Vector2 = strip["center"]
		quad.position = Vector3(center.x, 0.06, center.y)
		add_child(quad)

func refresh_texture() -> void:
	if _image == null or _texture == null:
		return
	for gy in range(GRID):
		for gx in range(GRID):
			var state := state_at_index(gy * GRID + gx)
			var alpha := ALPHA_UNEXPLORED
			if state == VISIBLE:
				alpha = 0.0
			elif state == EXPLORED:
				alpha = ALPHA_EXPLORED
			_image.set_pixel(gx, gy, Color(0, 0, 0, _linear_alpha(alpha)))
	_texture.update(_image)

# Maps an sRGB-space overlay alpha to the linear alpha that leaves the same
# luminance on screen after the 3D compositor blends it.
func _linear_alpha(alpha: float) -> float:
	if alpha <= 0.0:
		return 0.0
	return 1.0 - pow(1.0 - alpha, BLEND_GAMMA)

func overlay_texture() -> ImageTexture:
	return _texture
