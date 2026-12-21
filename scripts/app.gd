extends Node

# VETA E7 — game shell.
#
# The boot scene is this shell, not the map: intro → main menu → how to play,
# settings and the actual game. The world scene (`scenes/main.tscn`) is only
# instantiated when the player presses EMPEZAR, so no menu ever runs the
# simulation behind itself and the HUD only exists during play.

enum Screen { INTRO, MENU, HOW_TO, SETTINGS, GAME }

const SCREEN_NAMES := ["intro", "menu", "how_to", "settings", "game"]

const MainScene = preload("res://scenes/main.tscn")
const UIKit = preload("res://scripts/ui_kit.gd")
const SettingsPanelScript = preload("res://scripts/settings_panel.gd")

const SUBTITLE := "LA ULTIMA VETA"

# Decorative sector schematic for the main menu: two bases, the central pit and
# the vein pips, drawn as 1 px hairlines. No textures, no map data, no
# simulation behind the menu.
class SectorGlyph extends Control:
	const ACCENT := Color("#D9A21B")
	const RUST := Color("#B04A2A")
	const LINE := Color(0.788, 0.718, 0.604, 0.22)
	const DARK := Color(0.09, 0.086, 0.075, 1.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), LINE, false, 1.0)
		var center := Vector2(size.x * 0.5, size.y * 0.5)
		draw_circle(center, 22.0, DARK)
		draw_arc(center, 22.0, 0.0, TAU, 40, ACCENT, 1.0)
		draw_arc(center, 9.0, 0.0, TAU, 24, Color(0.851, 0.635, 0.106, 0.45), 1.0)
		draw_rect(Rect2(Vector2(size.x * 0.16, center.y - 8.0), Vector2(16, 16)), ACCENT, true)
		draw_rect(Rect2(Vector2(size.x * 0.80, center.y - 8.0), Vector2(16, 16)), RUST, true)
		for offset in [-40.0, 0.0, 40.0]:
			_pip(Vector2(size.x * 0.28, center.y + offset))
			_pip(Vector2(size.x * 0.70, center.y + offset))

	func _pip(point: Vector2) -> void:
		draw_rect(Rect2(point - Vector2(3, 3), Vector2(6, 6)), Color(0.851, 0.635, 0.106, 0.55), false, 1.0)

var screen: int = Screen.INTRO
var main = null
var audio = null

var menu_layer: CanvasLayer
var intro_screen: Control
var menu_screen: Control
var how_to_screen: Control
var settings_screen: Control
var intro_button: Button
var start_button: Button
var quit_button: Button
var settings_panel = null

func _ready() -> void:
	audio = get_node_or_null("/root/AudioManager")
	_build_ui()
	_show_screen(Screen.INTRO)
	print("VETA E7 shell ready: intro → menu → partida (el mundo se genera en EMPEZAR)")

# --- navigation -----------------------------------------------------------

func screen_name() -> String:
	return SCREEN_NAMES[screen]

func dismiss_intro() -> void:
	if screen != Screen.INTRO:
		return
	# First click of the session: from here on the ambient bed can play.
	if audio != null:
		audio.clear_duck()
		audio.play_music()
	_show_screen(Screen.MENU)

func start_game() -> void:
	if main != null:
		return
	get_tree().paused = false
	_show_screen(Screen.GAME)
	main = MainScene.instantiate()
	main.name = "Main"
	main.restart_requested.connect(_on_restart_requested)
	main.menu_requested.connect(_on_menu_requested)
	add_child(main)
	print("VETA: world generated on Start")

func stop_game() -> void:
	if main == null:
		return
	get_tree().paused = false
	remove_child(main)
	main.queue_free()
	main = null
	if audio != null:
		audio.stop_loop()
		audio.clear_duck()

func restart_game() -> void:
	stop_game()
	start_game()

func _show_screen(next: int) -> void:
	screen = next
	intro_screen.visible = next == Screen.INTRO
	menu_screen.visible = next == Screen.MENU
	how_to_screen.visible = next == Screen.HOW_TO
	settings_screen.visible = next == Screen.SETTINGS
	if next == Screen.SETTINGS and settings_panel != null:
		settings_panel.refresh()

func _on_restart_requested() -> void:
	restart_game()

func _on_menu_requested() -> void:
	stop_game()
	_show_screen(Screen.MENU)

func _on_start_pressed() -> void:
	UIKit.tick()
	start_game()

func _on_how_to_pressed() -> void:
	UIKit.tick()
	_show_screen(Screen.HOW_TO)

func _on_settings_pressed() -> void:
	UIKit.tick()
	_show_screen(Screen.SETTINGS)

func _on_back_pressed() -> void:
	UIKit.tick()
	_show_screen(Screen.MENU)

func _on_quit_pressed() -> void:
	UIKit.tick()
	# A project launched from the editor must not take the editor down with it.
	if OS.has_feature("editor"):
		return
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if screen == Screen.INTRO:
		match event.keycode:
			KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				dismiss_intro()
				get_viewport().set_input_as_handled()
	elif screen == Screen.SETTINGS or screen == Screen.HOW_TO:
		if event.keycode == KEY_ESCAPE:
			_on_back_pressed()
			get_viewport().set_input_as_handled()

# --- UI -------------------------------------------------------------------

func _build_ui() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.name = "Menus"
	menu_layer.layer = 50
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu_layer)

	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(root)

	intro_screen = _build_intro()
	menu_screen = _build_menu()
	how_to_screen = _build_how_to()
	settings_screen = _build_settings()
	for child in [intro_screen, menu_screen, how_to_screen, settings_screen]:
		root.add_child(child)

func _build_intro() -> Control:
	var screen_root := UIKit.screen_root("Intro", UIKit.INK)

	# A flat full-screen button owns the "click to start": any click lands here
	# no matter what the centred typography is doing.
	intro_button = Button.new()
	intro_button.name = "StartButton"
	intro_button.flat = true
	intro_button.focus_mode = Control.FOCUS_NONE
	intro_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro_button.pressed.connect(_on_intro_pressed)
	screen_root.add_child(intro_button)

	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_root.add_child(center)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var wordmark := UIKit.title("VETA", 136, UIKit.HELIX, 18)
	wordmark.name = "Wordmark"
	wordmark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(wordmark)

	var rule := UIKit.hline(180.0, UIKit.HELIX, 3.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(rule)

	var subtitle := UIKit.label(SUBTITLE, 20, UIKit.LIMESTONE, HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.add_theme_constant_override("outline_size", 0)
	box.add_child(subtitle)

	box.add_child(UIKit.label("SLICE E7  ·  MENU, PAUSA Y AJUSTES", 12, UIKit.QUIET, HORIZONTAL_ALIGNMENT_CENTER))

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size = Vector2(0, 54)
	box.add_child(spacer)

	box.add_child(UIKit.label("CLICK PARA EMPEZAR", 26, UIKit.CERAMIC, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.label("el click habilita el audio", 13, UIKit.QUIET, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.label("ESC o ENTER para saltear", 12, UIKit.QUIET, HORIZONTAL_ALIGNMENT_CENTER))
	return screen_root

func _on_intro_pressed() -> void:
	UIKit.tick()
	dismiss_intro()

func _build_menu() -> Control:
	var screen_root := UIKit.screen_root("Menu", Color("#1E1C18"))

	var wordmark := UIKit.title("VETA", 76, UIKit.HELIX, 12)
	wordmark.position = Vector2(120, 88)
	wordmark.size = Vector2(420, 92)
	screen_root.add_child(wordmark)

	var subtitle := UIKit.label(SUBTITLE, 14, UIKit.LIMESTONE)
	subtitle.position = Vector2(124, 182)
	screen_root.add_child(subtitle)

	var rule := UIKit.hline(360.0, UIKit.HELIX, 2.0)
	rule.position = Vector2(121, 214)
	screen_root.add_child(rule)

	var nav := VBoxContainer.new()
	nav.name = "Nav"
	nav.position = Vector2(120, 268)
	nav.add_theme_constant_override("separation", 10)
	nav.custom_minimum_size = Vector2(360, 0)
	screen_root.add_child(nav)
	start_button = _add_nav_button(nav, "EMPEZAR", true, _on_start_pressed)
	start_button.name = "StartButton"
	var how_to_button := _add_nav_button(nav, "COMO JUGAR", false, _on_how_to_pressed)
	how_to_button.name = "HowToButton"
	var settings_button := _add_nav_button(nav, "AJUSTES", false, _on_settings_pressed)
	settings_button.name = "SettingsButton"
	quit_button = _add_nav_button(nav, "SALIR", false, _on_quit_pressed)
	quit_button.name = "QuitButton"
	# In a project run from the editor, quitting would close the editor itself.
	quit_button.disabled = OS.has_feature("editor")
	if quit_button.disabled:
		quit_button.tooltip_text = "SALIR solo cierra la aplicacion en un build de escritorio"

	# Right column: a schematic of the slice, not a screenshot of a running map.
	var sector := UIKit.label("MAPA  ·  120 x 120 M", 12, UIKit.HELIX)
	sector.position = Vector2(940, 288)
	screen_root.add_child(sector)

	var glyph := SectorGlyph.new()
	glyph.name = "Sector"
	glyph.position = Vector2(940, 316)
	glyph.size = Vector2(420, 220)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_root.add_child(glyph)

	var legend := UIKit.label("DOS FORJAS  ·  SEIS VETAS  ·  MENA FINITA", 12, UIKit.QUIET)
	legend.position = Vector2(940, 552)
	screen_root.add_child(legend)

	var footer := UIKit.label("VETA  ·  SLICE E7  ·  GODOT 4.7.2", 12, UIKit.QUIET)
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 120.0
	footer.offset_top = -52.0
	footer.offset_bottom = -26.0
	screen_root.add_child(footer)

	var hint := UIKit.label("ESC PAUSA EN PARTIDA  ·  M MUTE", 12, UIKit.QUIET, HORIZONTAL_ALIGNMENT_RIGHT)
	hint.anchor_left = 1.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -520.0
	hint.offset_right = -120.0
	hint.offset_top = -52.0
	hint.offset_bottom = -26.0
	screen_root.add_child(hint)
	return screen_root

func _add_nav_button(parent: Node, text: String, primary: bool, callback: Callable) -> Button:
	var button := UIKit.button(text, primary)
	button.custom_minimum_size = Vector2(360, 56)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

const CONTROLS := [
	["Raton izquierdo", "seleccionar, caja de seleccion y construir"],
	["Raton derecho", "mover, atacar o cancelar la colocacion"],
	["Shift + clic derecho", "ataque-move"],
	["WASD / flechas", "paneo de camara"],
	["Rueda del mouse", "zoom entre 25 y 90 m"],
	["Q / E", "girar la camara en pasos de 90 grados"],
	["1 ... 9", "recuperar grupo  ·  Ctrl+1...9 asigna"],
	["Catalogo inferior", "pozo, repetidora, refineria y solar"],
	["Esc", "pausa la partida"],
	["M  ·  + / -", "mute y volumen master en pasos de 10%"],
	["Minimapa", "clic para mover el foco de la camara"],
]

func _build_how_to() -> Control:
	var screen_root := UIKit.screen_root("HowTo", Color("#1A1815"))

	var heading := UIKit.title("COMO JUGAR", 44, UIKit.HELIX, 10)
	heading.position = Vector2(120, 76)
	heading.size = Vector2(700, 58)
	screen_root.add_child(heading)

	var rule := UIKit.hline(360.0, UIKit.HELIX, 2.0)
	rule.position = Vector2(121, 142)
	screen_root.add_child(rule)

	var objective := UIKit.label(
		"Destruye la Forja enemiga sin perder la tuya. La mena es finita: cada veta tiene reserva y los pozos solo rinden dentro de la red de tu Forja o de una repetidora. Sin energia los pozos se detienen. Las oleadas enemigas salen cada 90 segundos.",
		16, UIKit.CERAMIC)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.position = Vector2(120, 162)
	objective.size = Vector2(720, 84)
	screen_root.add_child(objective)

	var section := UIKit.label("CONTROLES", 13, UIKit.HELIX)
	section.position = Vector2(120, 268)
	screen_root.add_child(section)

	var grid := GridContainer.new()
	grid.name = "Controls"
	grid.columns = 2
	grid.position = Vector2(120, 296)
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 7)
	screen_root.add_child(grid)

	for entry in CONTROLS:
		var key := UIKit.label(String(entry[0]), 15, UIKit.LIMESTONE)
		key.custom_minimum_size = Vector2(230, 0)
		grid.add_child(key)
		var action := UIKit.label(String(entry[1]), 15, UIKit.CERAMIC)
		action.custom_minimum_size = Vector2(560, 0)
		grid.add_child(action)

	var back := UIKit.button("VOLVER", false)
	back.name = "BackButton"
	back.custom_minimum_size = Vector2(180, 48)
	back.position = Vector2(120, 796)
	back.pressed.connect(_on_back_pressed)
	screen_root.add_child(back)
	return screen_root

func _build_settings() -> Control:
	var screen_root := UIKit.screen_root("Settings", Color("#1A1815"))
	settings_panel = SettingsPanelScript.new()
	settings_panel.name = "Settings"
	settings_panel.closed.connect(_on_back_pressed)
	screen_root.add_child(settings_panel)
	return screen_root
