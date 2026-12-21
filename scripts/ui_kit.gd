extends RefCounted

# Shared look for the E7 shell and the in-game overlays: palette, typography
# and the button/panel styles. Everything is built from theme overrides, so the
# project still ships no theme resources, fonts or images.

const BASALT := Color("#26241F")
const DEEP := Color("#171613")
const INK := Color("#12110F")
const LIMESTONE := Color("#C9B79A")
const HELIX := Color("#D9A21B")
const CERAMIC := Color("#E9E3D6")
const DANGER := Color("#D9432F")
const RUST := Color("#B04A2A")
const QUIET := Color(0.788, 0.718, 0.604, 0.6)
const PANEL_BG := Color(0.149, 0.141, 0.122)

# Every menu action ticks through the same synthesized HUD click, so the shell
# sounds like the game and not like a separate application.
static func tick() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var audio := tree.root.get_node_or_null("AudioManager")
	if audio != null:
		audio.play_sfx("hud_click")

static func label(text: String, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var node := Label.new()
	node.text = text
	node.horizontal_alignment = align
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node

# Display type: the same flat palette as the HUD, with a basalt outline so the
# wordmark stays legible over any background.
static func title(text: String, size: int, color: Color, outline: int = 8) -> Label:
	var node := label(text, size, color)
	node.add_theme_color_override("font_outline_color", BASALT)
	node.add_theme_constant_override("outline_size", outline)
	return node

static func hline(width: float = 0.0, color: Color = HELIX, height: float = 2.0) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(width, height)
	if width > 0.0:
		line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return line

static func panel_style(alpha: float = 0.96) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(PANEL_BG, alpha)
	style.border_color = Color(HELIX, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style

static func panel(node_name: String = "Panel") -> Panel:
	var node := Panel.new()
	node.name = node_name
	node.add_theme_stylebox_override("panel", panel_style())
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	return node

# Menu button. `primary` is the single call to action of a screen: amber fill,
# basalt text. Secondary buttons are dark plates with an amber hairline.
static func button(text: String, primary: bool = false) -> Button:
	var node := Button.new()
	node.text = text
	node.focus_mode = Control.FOCUS_NONE
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.custom_minimum_size = Vector2(0, 52)
	node.add_theme_font_size_override("font_size", 18)
	node.add_theme_color_override("font_color", BASALT if primary else CERAMIC)
	node.add_theme_color_override("font_hover_color", BASALT if primary else HELIX)
	node.add_theme_color_override("font_pressed_color", BASALT)
	node.add_theme_color_override("font_disabled_color", Color(0.788, 0.718, 0.604, 0.5))

	var normal := StyleBoxFlat.new()
	if primary:
		normal.bg_color = HELIX
		normal.border_color = HELIX
	else:
		normal.bg_color = Color(0.114, 0.106, 0.09, 0.9)
		normal.border_color = Color(HELIX, 0.35)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(2)
	normal.content_margin_left = 22.0
	normal.content_margin_right = 16.0
	node.add_theme_stylebox_override("normal", normal)

	var hover: StyleBoxFlat = normal.duplicate()
	if primary:
		hover.bg_color = Color("#E8B93C")
		hover.border_color = Color("#E8B93C")
	else:
		hover.bg_color = Color(0.184, 0.169, 0.141, 1.0)
		hover.border_color = HELIX
	node.add_theme_stylebox_override("hover", hover)

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(HELIX, 0.82)
	pressed.border_color = HELIX
	node.add_theme_stylebox_override("pressed", pressed)

	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color(0.098, 0.094, 0.082, 0.7)
	disabled.border_color = Color(HELIX, 0.18)
	node.add_theme_stylebox_override("disabled", disabled)
	return node

# Full-rect control that swallows clicks. Every screen sits on one of these so
# a stray click never reaches anything behind the menu.
static func screen_root(node_name: String, background: Color) -> Control:
	var root := Control.new()
	root.name = node_name
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = background
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	return root
