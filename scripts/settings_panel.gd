extends Control

# E7 settings panel: Master / Music / SFX between 0 and 100, mute, applied to
# the live buses on every change and persisted to user://settings.cfg.
#
# The panel owns no navigation: it emits `closed` and the host (main menu or
# pause screen) decides where "VOLVER" goes. The mute button remembers the
# master level it muted, so unmuting returns to the previous volume instead of
# snapping to full.

signal closed

const UIKit = preload("res://scripts/ui_kit.gd")

const BUSES := [
	{"name": "Master", "title": "MASTER"},
	{"name": "Music", "title": "MUSICA"},
	{"name": "SFX", "title": "EFECTOS"},
]
const PANEL_SIZE := Vector2(560, 476)

var audio = null
var _sliders: Dictionary = {}
var _values: Dictionary = {}
var _mute_button: Button = null
var _panel: Panel = null

func _ready() -> void:
	audio = get_node_or_null("/root/AudioManager")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	refresh()
	if audio != null and audio.has_signal("mute_changed"):
		audio.mute_changed.connect(_on_mute_changed)

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.071, 0.067, 0.059, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = Panel.new()
	_panel.name = "SettingsPanel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -PANEL_SIZE.x * 0.5
	_panel.offset_right = PANEL_SIZE.x * 0.5
	_panel.offset_top = -PANEL_SIZE.y * 0.5
	_panel.offset_bottom = PANEL_SIZE.y * 0.5
	_panel.add_theme_stylebox_override("panel", UIKit.panel_style())
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 34)
	_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	box.add_child(UIKit.title("AJUSTES", 34, UIKit.HELIX))
	box.add_child(UIKit.label("se aplican al instante y se guardan en user://settings.cfg", 12, UIKit.QUIET))
	box.add_child(UIKit.hline(0.0, UIKit.HELIX, 1.0))

	for entry in BUSES:
		var row := HBoxContainer.new()
		row.name = "Row%s" % String(entry["name"])
		row.add_theme_constant_override("separation", 14)

		var caption := UIKit.label(String(entry["title"]), 15, UIKit.CERAMIC)
		caption.custom_minimum_size = Vector2(104, 0)
		row.add_child(caption)

		var slider := HSlider.new()
		slider.name = "Slider%s" % String(entry["name"])
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.value = 100.0
		slider.custom_minimum_size = Vector2(0, 28)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.add_theme_stylebox_override("slider", _track_style())
		slider.add_theme_stylebox_override("grabber_area", _fill_style())
		slider.add_theme_stylebox_override("grabber_area_highlight", _fill_style())
		slider.value_changed.connect(_on_slider_changed.bind(String(entry["name"])))
		row.add_child(slider)

		var value_label := UIKit.label("100%", 14, UIKit.HELIX, HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size = Vector2(52, 0)
		row.add_child(value_label)

		_sliders[String(entry["name"])] = slider
		_values[String(entry["name"])] = value_label
		box.add_child(row)

	var mute_row := HBoxContainer.new()
	mute_row.name = "MuteRow"
	mute_row.add_theme_constant_override("separation", 14)
	mute_row.add_child(UIKit.label("SILENCIO", 15, UIKit.CERAMIC))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mute_row.add_child(spacer)
	_mute_button = UIKit.button("NO", false)
	_mute_button.name = "MuteButton"
	_mute_button.custom_minimum_size = Vector2(120, 40)
	_mute_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mute_button.pressed.connect(_on_mute_pressed)
	mute_row.add_child(_mute_button)
	box.add_child(mute_row)

	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.custom_minimum_size = Vector2(0, 8)
	box.add_child(gap)

	var back := UIKit.button("VOLVER", false)
	back.name = "BackButton"
	back.custom_minimum_size = Vector2(180, 46)
	back.pressed.connect(_on_back_pressed)
	box.add_child(back)

func _track_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.086, 0.075, 1.0)
	style.border_color = Color(UIKit.HELIX, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(1)
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style

func _fill_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UIKit.HELIX, 0.85)
	style.set_corner_radius_all(1)
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style

# --- values ---------------------------------------------------------------

func refresh() -> void:
	if audio == null:
		return
	for bus_name in _sliders.keys():
		var percent := int(round(float(audio.percent_of(bus_name))))
		_sliders[bus_name].set_value_no_signal(percent)
		_values[bus_name].text = "%d%%" % percent
	_update_mute()

func slider_value(bus_name: String) -> int:
	if not _sliders.has(bus_name):
		return -1
	return int(round(_sliders[bus_name].value))

# Moving the slider is the same path the player takes; the signal applies the
# bus, writes the file and refreshes the readout.
func set_slider_value(bus_name: String, percent: float) -> void:
	if not _sliders.has(bus_name):
		return
	_sliders[bus_name].value = clampf(percent, 0.0, 100.0)

func _on_slider_changed(value: float, bus_name: String) -> void:
	if audio == null:
		return
	audio.set_bus_percent(bus_name, value)
	_values[bus_name].text = "%d%%" % int(round(value))
	audio.save_settings()
	_update_mute()

func _on_mute_pressed() -> void:
	UIKit.tick()
	if audio == null:
		return
	audio.set_muted(not audio.muted)
	audio.save_settings()
	_update_mute()

func _on_mute_changed(_muted: bool) -> void:
	_update_mute()

func _on_back_pressed() -> void:
	UIKit.tick()
	closed.emit()

func _update_mute() -> void:
	if _mute_button == null:
		return
	var muted := audio != null and bool(audio.muted)
	_mute_button.text = "SI" if muted else "NO"
	_mute_button.add_theme_color_override("font_color", UIKit.DANGER if muted else UIKit.CERAMIC)
	_mute_button.add_theme_color_override("font_hover_color", UIKit.DANGER if muted else UIKit.HELIX)
