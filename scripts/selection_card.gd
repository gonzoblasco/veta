extends Panel

class_name SelectionCard

# E9 selection card (bottom left, above the build bar). Replaces the one-line
# "SELECCION" text:
#   one unit        type, health bar a/b, damage, range, state
#   several units   count per type and an aggregate health bar
#   own structure   type and status (en obra N% / operativa / fuera de red /
#                   sin energía); the drill keeps its E8 panel too
# Every number is read from the live nodes (unit.damage, unit.attack_range,
# unit.current_health, Structure.net_extraction_rate...): the card holds no copy
# of any stat. It lives on the HUD layer, so pause and menus hide it with the HUD;
# it also hides itself when nothing is selected. Refreshes at 5 Hz and on every
# selection change.

const StructureScript = preload("res://scripts/structure.gd")

const REFRESH_INTERVAL := 0.2
const PANEL_SIZE := Vector2(420, 84)
const BAR_POS := Vector2(14, 34)
const BAR_SIZE := Vector2(250, 14)
const COLOR_HELIX := Color("#D9A21B")
const COLOR_LIMESTONE := Color("#C9B79A")
const COLOR_CERAMIC := Color("#E9E3D6")
const COLOR_DANGER := Color("#D9432F")
const COLOR_BASALT := Color("#26241F")
const PANEL_BG := Color(0.149, 0.141, 0.122, 0.92)

const UNIT_LABELS := {
	"explorer": "EXPLORADOR",
	"tank": "TANQUE",
	"artillery": "ARTILLERÍA",
	"constructor": "CONSTRUCTOR",
}

var selection = null
var build_manager = null
var economy = null

var title_label: Label
var state_label: Label
var health_label: Label
var stats_label: Label
var _bar_back: ColorRect
var _bar_fill: ColorRect
var _accum: float = 0.0

func _ready() -> void:
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = Color(COLOR_HELIX, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", style)

	title_label = _make_label(Vector2(14, 8), 16, COLOR_HELIX)
	state_label = _make_label(Vector2(214, 9), 14, COLOR_CERAMIC)
	state_label.size = Vector2(192, 20)
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar_back = ColorRect.new()
	_bar_back.color = COLOR_BASALT
	_bar_back.position = BAR_POS
	_bar_back.size = BAR_SIZE
	_bar_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_back)
	_bar_fill = ColorRect.new()
	_bar_fill.color = COLOR_HELIX
	_bar_fill.position = BAR_POS
	_bar_fill.size = Vector2(0, BAR_SIZE.y)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_fill)
	health_label = _make_label(Vector2(276, 30), 14, COLOR_CERAMIC)
	stats_label = _make_label(Vector2(14, 56), 14, COLOR_LIMESTONE)
	visible = false

func _make_label(pos: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	return label

func bind(p_selection, p_build_manager, p_economy) -> void:
	selection = p_selection
	build_manager = p_build_manager
	economy = p_economy
	if selection != null:
		selection.selection_changed.connect(refresh_now)

func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	if _accum >= REFRESH_INTERVAL:
		_accum = 0.0
		refresh_now()

func refresh_now() -> void:
	_accum = 0.0
	if selection == null or not is_instance_valid(selection) or title_label == null:
		return
	var structure = selection.selected_structure
	if structure != null and is_instance_valid(structure):
		_show_structure(structure)
		return
	var units: Array = []
	for unit in selection.selected_units:
		if is_instance_valid(unit) and unit.current_health > 0:
			units.append(unit)
	if units.is_empty():
		visible = false
	elif units.size() == 1:
		_show_unit(units[0])
	else:
		_show_group(units)

# --- views ---------------------------------------------------------------

func _show_unit(unit) -> void:
	visible = true
	title_label.text = unit_label(unit.unit_type)
	state_label.text = unit_state(unit)
	stats_label.text = "DAÑO %d  ·  ALCANCE %s" % [unit.damage, range_text(unit.attack_range)]
	_set_health(unit.current_health, unit.max_health)

func _show_group(units: Array) -> void:
	visible = true
	var counts: Dictionary = {}
	var health := 0
	var max_health := 0
	for unit in units:
		counts[unit.unit_type] = int(counts.get(unit.unit_type, 0)) + 1
		health += unit.current_health
		max_health += unit.max_health
	title_label.text = "%d UNIDADES" % units.size()
	state_label.text = ""
	stats_label.text = counts_text(counts)
	_set_health(health, max_health)

func _show_structure(structure) -> void:
	visible = true
	title_label.text = structure_label(structure)
	state_label.text = ""
	stats_label.text = structure_status(structure, economy, build_manager.structures if build_manager != null else [])
	var kind = structure.get("type")
	if structure.get("under_construction") == true:
		# The bar reads as construction progress for a building site.
		_bar_back.visible = true
		_bar_fill.visible = true
		health_label.text = "%d%%" % int(round(structure.build_fraction() * 100.0))
		_fill_bar(structure.build_fraction(), false)
	elif kind != null and kind == StructureScript.Type.FORGE:
		_set_health(structure.health, structure.max_health)
	else:
		_bar_back.visible = false
		_bar_fill.visible = false
		health_label.text = ""

func _set_health(current: int, maximum: int) -> void:
	_bar_back.visible = true
	_bar_fill.visible = true
	health_label.text = "%d/%d" % [current, maximum]
	var ratio := float(current) / float(maxi(maximum, 1))
	_fill_bar(ratio, ratio < 0.3)

func _fill_bar(ratio: float, danger: bool) -> void:
	_bar_fill.size = Vector2(BAR_SIZE.x * clampf(ratio, 0.0, 1.0), BAR_SIZE.y)
	_bar_fill.color = COLOR_DANGER if danger else COLOR_HELIX

# --- pure text helpers (static: tests and captures call them directly) ----

static func unit_label(unit_type: String) -> String:
	return UNIT_LABELS.get(unit_type, unit_type.to_upper())

# quieta / en movimiento / atacando, from the unit's own order state.
static func unit_state(unit) -> String:
	if unit.attack_target != null and is_instance_valid(unit.attack_target):
		return "atacando"
	if unit.has_move_target:
		return "en movimiento"
	return "quieta"

static func range_text(attack_range: float) -> String:
	if attack_range <= 0.0:
		return "—"
	return "%.1f m" % attack_range

# "2 TANQUE  ·  1 EXPLORADOR", most numerous first.
static func counts_text(counts: Dictionary) -> String:
	var keys: Array = counts.keys()
	keys.sort_custom(func(a, b) -> bool:
		if counts[a] != counts[b]:
			return counts[a] > counts[b]
		return String(a) < String(b))
	var parts := PackedStringArray()
	for key in keys:
		parts.append("%d %s" % [counts[key], unit_label(String(key))])
	return "  ·  ".join(parts)

static func structure_label(structure) -> String:
	if structure.has_method("is_forge") and structure.is_forge():
		return StructureScript.LABELS[StructureScript.Type.FORGE]
	return StructureScript.LABELS.get(structure.get("type"), "ESTRUCTURA")

# en obra N% / sin energía / fuera de red / veta agotada / operativa.
static func structure_status(structure, economy, structures: Array) -> String:
	if structure.get("under_construction") == true:
		return "en obra %d%%" % int(round(structure.build_fraction() * 100.0))
	if structure.has_method("is_forge") and structure.is_forge():
		return "operativa"
	var draws_power: bool = structure.power_draw < 0.0
	if draws_power and economy != null and economy.energy <= 0:
		return "sin energía"
	if structure.has_method("is_drill") and structure.is_drill():
		if structure.linked_vein != null and structure.linked_vein.reserve <= 0:
			return "veta agotada"
	var consumer: bool = structure.type == StructureScript.Type.DRILL or structure.type == StructureScript.Type.REFINERY
	if consumer and not StructureScript.is_in_network(structure, structures):
		return "fuera de red"
	return "operativa"
