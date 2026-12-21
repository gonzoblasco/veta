extends NavigationRegion3D
class_name VetaNavigation

# E5 navigation for the 120x120 m mine.
#
# The navmesh is baked at runtime from geometry generated in script: a ring
# between the pit clearance (a hole, so no path ever crosses the central pit)
# and the map boundary (the map edge is the outer limit). Baking happens in
# `_ready` with NavigationServer3D.bake_from_source_geometry_data, so the
# slice never depends on an editor bake or a binary resource.
#
# The ring's outer edge is squared off to the map boundary: a pure circle would
# clip the four corners of the playable square.

const MAP_SIZE := 120.0
const MAP_HALF := MAP_SIZE * 0.5
# Navigable limit: 2 m inside the visual map edge, so units never stand on the
# apron. Recast erodes the border by the agent radius on top of this.
const NAV_BOUNDARY := 58.0
const PIT_RADIUS := 10.5
# The pit rim is 12.5 m across; 3 m of clearance keeps units and their bodies
# off the rim instead of letting them graze the hole edge.
const PIT_CLEARANCE := 3.0
const HOLE_RADIUS := PIT_RADIUS + PIT_CLEARANCE
const RING_SEGMENTS := 64
# Voxel-aligned agent dimensions: Recast warns when these are not multiples of
# cell_size / cell_height.
const AGENT_RADIUS := 0.5
const AGENT_HEIGHT := 1.75
const CELL_SIZE := 0.5
const CELL_HEIGHT := 0.25
const MAX_CLIMB := 0.25
# Inset used when clamping a point outside the map before asking the server.
const EDGE_INSET := 1.0
# Extra margin past the hole edge when clamping a destination inside the pit.
const HOLE_MARGIN := 0.25

var baked: bool = false
var polygon_count: int = 0


func _ready() -> void:
	name = "Navigation"
	add_to_group("navigation")
	_bake()


func _bake() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.agent_radius = AGENT_RADIUS
	navmesh.agent_height = AGENT_HEIGHT
	navmesh.agent_max_climb = MAX_CLIMB
	navmesh.cell_size = CELL_SIZE
	navmesh.cell_height = CELL_HEIGHT

	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(ring_faces(HOLE_RADIUS, NAV_BOUNDARY, RING_SEGMENTS), Transform3D.IDENTITY)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)

	navigation_mesh = navmesh
	polygon_count = navmesh.get_polygon_count()
	baked = polygon_count > 0
	if baked:
		print("Navigation: baked %d polygons, hole r=%.1f, boundary half-extent=%.1f" % [
			polygon_count, HOLE_RADIUS, NAV_BOUNDARY])
	else:
		push_error("Navigation: navmesh bake produced no polygons")


# Ring between the pit hole and the square map boundary, as up-facing
# triangles. Winding matters: Recast rejects downward-facing faces and bakes
# an empty mesh.
static func ring_faces(inner_radius: float, boundary: float, segments: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in range(segments):
		var a1 := TAU * float(i) / float(segments)
		var a2 := TAU * float(i + 1) / float(segments)
		var dir1 := Vector3(cos(a1), 0.0, sin(a1))
		var dir2 := Vector3(cos(a2), 0.0, sin(a2))
		# Scale each direction until it lands on the square boundary.
		var outer1 := dir1 * (boundary / maxf(absf(dir1.x), absf(dir1.z)))
		var outer2 := dir2 * (boundary / maxf(absf(dir2.x), absf(dir2.z)))
		var inner1 := dir1 * inner_radius
		var inner2 := dir2 * inner_radius
		faces.append_array([inner1, outer1, outer2, inner1, outer2, inner2])
	return faces


func is_map_ready() -> bool:
	if not baked:
		return false
	var map := get_navigation_map()
	if not map.is_valid():
		return false
	return NavigationServer3D.map_get_iteration_id(map) > 0


# Nearest navigable point for an order. Points outside the map and points
# inside the pit are pulled back geometrically first, then snapped to the baked
# navmesh once the server has synchronized.
func clamp_point(point: Vector3) -> Vector3:
	var flat := Vector3(point.x, 0.0, point.z)
	var limit := MAP_HALF - EDGE_INSET
	flat.x = clampf(flat.x, -limit, limit)
	flat.z = clampf(flat.z, -limit, limit)

	var radius := Vector2(flat.x, flat.z).length()
	var min_radius := HOLE_RADIUS + AGENT_RADIUS + HOLE_MARGIN
	if radius < min_radius:
		if radius < 0.001:
			flat = Vector3(min_radius, 0.0, 0.0)
		else:
			flat *= min_radius / radius

	if not is_map_ready():
		return flat

	var snapped := NavigationServer3D.map_get_closest_point(get_navigation_map(), flat)
	if snapped == Vector3.ZERO and flat != Vector3.ZERO:
		return flat
	return Vector3(snapped.x, 0.0, snapped.z)
