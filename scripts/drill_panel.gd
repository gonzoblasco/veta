extends Panel

class_name DrillPanel

# E8 drill panel (G09, G15): shown only while an own drill is selected. It reads
# reserve, the real extraction rate and the depletion time. The rate comes from
# Structure.net_extraction_rate, the same function the economy tick uses, so the
# panel cannot disagree with the economy. It refreshes at 5 Hz, the same cadence as
# the selection card, so both show the same percentages. The HUD layer that owns
# this panel is hidden in pause and menus, so the panel hides there too.

const StructureScript = preload("res://scripts/structure.gd")

const REFRESH_INTERVAL := 0.2
const PANEL_SIZE := Vector2(396, 118)
const COLOR_HELIX := Color("#D9A21B")
const COLOR_LIMESTONE := Color("#C9B79A")
const COLOR_CERAMIC := Color("#E9E3D6")
const COLOR_DANGER := Color("#D9432F")
const COLOR_BASALT := Color("#26241F")
const PANEL_BG := Color(0.149, 0.141, 0.122, 0.92)

var drill = null
var build_manager = null
var economy = null

var reserve_label: Label
var rate_label: Label
var time_label: Label
var status_label: Label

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

	_make_label(Vector2(14, 8), 13, COLOR_LIMESTONE).text = "POZO"
	# The three columns live in a GridContainer, not at fixed x positions: each
	# column is as wide as its widest text, so a two-digit rate pushes the next
	# column right instead of overlapping it.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(14, 26)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 24)
	add_child(grid)
	for header in ["RESERVA", "TASA", "AGOTA EN"]:
		var title := _new_label(13, COLOR_LIMESTONE)
		title.text = header
		grid.add_child(title)
	reserve_label = _new_label(22, COLOR_HELIX)
	rate_label = _new_label(22, COLOR_CERAMIC)
	time_label = _new_label(22, COLOR_CERAMIC)
	grid.add_child(reserve_label)
	grid.add_child(rate_label)
	grid.add_child(time_label)
	status_label = _make_label(Vector2(14, 88), 14, COLOR_LIMESTONE)
	visible = false

func _make_label(pos: Vector2, font_size: int, color: Color) -> Label:
	var label := _new_label(font_size, color)
	label.position = pos
	add_child(label)
	return label

func _new_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_BASALT)
	label.add_theme_constant_override("outline_size", 4)
	return label

# The panel reads the economy and the structure list of the player's base.
func bind(p_build_manager, p_economy) -> void:
	build_manager = p_build_manager
	economy = p_economy

# Shows the panel for an own drill, hides it for anything else or for null.
# Re-selecting the same drill keeps the refresh timer running, so the 5 Hz
# cadence is not reset by the HUD's own sync.
func show_drill(p_drill) -> void:
	var target = null
	if p_drill != null and is_instance_valid(p_drill) and p_drill.has_method("is_drill") and p_drill.is_drill():
		target = p_drill
	if target == drill and visible == (target != null):
		return
	drill = target
	_accum = 0.0
	visible = target != null
	refresh_now()

func _process(delta: float) -> void:
	if not visible or drill == null:
		return
	_accum += delta
	if _accum >= REFRESH_INTERVAL:
		_accum = 0.0
		refresh_now()

func refresh_now() -> void:
	if drill == null or not is_instance_valid(drill) or economy == null or build_manager == null:
		return
	var vein = drill.linked_vein
	var reserve := 0
	if vein != null:
		reserve = int(vein.reserve)
	var rate: float = drill.net_extraction_rate(economy, build_manager.structures)
	var mult: float = StructureScript.compute_extraction_multiplier(drill, build_manager.structures)
	reserve_label.text = "%d" % reserve
	rate_label.text = "%.1f mena/s" % rate
	time_label.text = time_text(reserve, rate)
	status_label.text = status_text(reserve, economy.energy, mult)
	var blocked: bool = reserve <= 0 or int(economy.energy) <= 0
	if drill.under_construction:
		# E9: a drill still being built does not extract; say so instead of a rate.
		status_label.text = "en obra %d%%: aún no extrae" % int(round(drill.build_fraction() * 100.0))
		blocked = false
	status_label.add_theme_color_override("font_color", COLOR_DANGER if blocked else COLOR_LIMESTONE)

# Seconds left as mm:ss, rounded up so a live vein never reads 00:00.
static func format_mmss(seconds: float) -> String:
	var total := int(ceilf(maxf(seconds, 0.0)))
	return "%02d:%02d" % [total / 60, total % 60]

# "agotada" when the reserve is gone; an em dash when the rate is 0, so the
# panel never divides by zero or shows infinity.
static func time_text(reserve: int, rate: float) -> String:
	if reserve <= 0:
		return "agotada"
	if rate <= 0.0:
		return "—"
	return format_mmss(float(reserve) / rate)

static func status_text(reserve: int, energy: int, mult: float) -> String:
	if reserve <= 0:
		return "VETA AGOTADA"
	if energy <= 0:
		return "sin energía: el pozo no extrae"
	var network := "en red" if mult >= 1.0 else "fuera de red"
	return "%s  ·  ×%.2f" % [network, mult]
