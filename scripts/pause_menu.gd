extends CanvasLayer

# E7 pause screen. The tree is already paused when this layer appears, so the
# layer (and everything under it) runs with PROCESS_MODE_ALWAYS: the buttons and
# the Esc key keep working while the world is frozen.
#
# Resume / Settings / Restart / Main menu. Settings swaps this list for the
# shared settings panel; Esc inside settings goes back to the list, Esc on the
# list resumes the game.

signal resume_requested
signal restart_requested
signal menu_requested

const UIKit = preload("res://scripts/ui_kit.gd")
const SettingsPanelScript = preload("res://scripts/settings_panel.gd")

var settings_panel = null
var _list_panel: Panel = null

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.055, 0.051, 0.043, 0.9)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	_list_panel = Panel.new()
	_list_panel.name = "PausePanel"
	_list_panel.anchor_left = 0.5
	_list_panel.anchor_right = 0.5
	_list_panel.anchor_top = 0.5
	_list_panel.anchor_bottom = 0.5
	_list_panel.offset_left = -244.0
	_list_panel.offset_right = 244.0
	_list_panel.offset_top = -238.0
	_list_panel.offset_bottom = 238.0
	_list_panel.add_theme_stylebox_override("panel", UIKit.panel_style())
	root.add_child(_list_panel)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 34)
	_list_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	box.add_child(UIKit.title("PAUSA", 40, UIKit.HELIX))
	box.add_child(UIKit.label("LA PARTIDA ESTA DETENIDA", 12, UIKit.QUIET))
	box.add_child(UIKit.hline(0.0, UIKit.HELIX, 1.0))

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size = Vector2(0, 6)
	box.add_child(spacer)

	_add_button(box, "REANUDAR", true, func() -> void:
		UIKit.tick()
		resume_requested.emit())
	_add_button(box, "AJUSTES", false, func() -> void:
		UIKit.tick()
		open_settings())
	_add_button(box, "REINICIAR", false, func() -> void:
		UIKit.tick()
		restart_requested.emit())
	_add_button(box, "MENU PRINCIPAL", false, func() -> void:
		UIKit.tick()
		menu_requested.emit())

	var hint := UIKit.label("ESC reanuda  ·  la simulacion esta en pausa", 12, UIKit.QUIET)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

	settings_panel = SettingsPanelScript.new()
	settings_panel.name = "Settings"
	settings_panel.visible = false
	settings_panel.closed.connect(_on_settings_closed)
	root.add_child(settings_panel)

func _add_button(parent: Node, text: String, primary: bool, callback: Callable) -> Button:
	var button := UIKit.button(text, primary)
	button.custom_minimum_size = Vector2(0, 48)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

# --- settings swap --------------------------------------------------------

func open_settings() -> void:
	if settings_panel == null:
		return
	_list_panel.visible = false
	settings_panel.visible = true
	settings_panel.refresh()

func close_settings() -> void:
	if settings_panel == null:
		return
	settings_panel.visible = false
	_list_panel.visible = true

func _on_settings_closed() -> void:
	close_settings()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		# Mark the event handled first: resuming removes this layer from the
		# tree, and an unhandled Esc would otherwise reach the freshly resumed
		# world and pause it again in the same dispatch.
		var viewport := get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()
		handle_escape()

# Esc in settings goes back one screen; Esc on the list resumes the game.
func handle_escape() -> void:
	if settings_panel != null and settings_panel.visible:
		close_settings()
		return
	resume_requested.emit()
