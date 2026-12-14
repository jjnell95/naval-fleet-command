extends RefCounted
## Local themes for the operations desk, briefing and mission workshop.
## None of their control colours reach the command screen behind them.

const TEXT := Color("e7f1f6")
const LABEL := Color("a7c7d8")
const CYAN := Color("7ad7ec")
const AMBER := Color("f6c764")
const FACE := Color("243f51")
const BORDER := Color("476577")
const FIELD := Color("091a28")
const INK := Color("071624")

const WARNING := Color("ff9a91")
static var _theme: Theme
static var _workshop: Theme


static func _box(color: Color, line: Color, h := 0.0, v := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = line
	style.set_border_width_all(1 if line.a > 0 else 0)
	style.content_margin_left = h
	style.content_margin_right = h
	style.content_margin_top = v
	style.content_margin_bottom = v
	return style


static func body_font() -> Font:
	return preload("res://assets/fonts/DejaVuSansCondensed.ttf")


static func sheet() -> Theme:
	if _theme:
		return _theme
	var t := UITheme.data_theme().duplicate() as Theme
	t.set_font("normal_font", "RichTextLabel", body_font())
	var plate := _box(Color("102332"), BORDER, 22, 15)
	plate.shadow_size = 12
	plate.shadow_color = Color("00000099")
	plate.shadow_offset = Vector2(0, 6)
	t.set_stylebox("panel", "MenuPanel", plate)
	t.set_stylebox("panel", "JfcDialog", _box(Color("102332"), BORDER, 16, 14))
	t.set_stylebox("panel", "CardPanel", _box(Color("0c1e2d"), Color("355365"), 16, 10))
	t.set_stylebox("panel", "MenuList", _box(FIELD, BORDER, 5, 4))
	var selected := _box(Color("174b64"), AMBER)
	selected.set_border_width_all(0)
	selected.border_width_left = 3
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		t.set_stylebox(state, "MenuList", selected)
	t.set_stylebox("hovered", "MenuList", _box(Color("163245"), Color.TRANSPARENT))
	t.set_stylebox("focus", "MenuList", _outline(CYAN))
	t.set_color("title_color", "RowListText", TEXT)
	t.set_color("detail_color", "RowListText", LABEL)
	t.set_color("selected_detail_color", "RowListText", Color.WHITE)
	t.set_color("badge_color", "RowListText", AMBER)
	for type in ["Button", "MenuButton", "MenuBigButton", "TabButton", "PrimaryButton", "OptionButton"]:
		_keys(t, type)
	for type in ["MenuCaption", "TitleLabel", "HeaderLabel"]:
		t.set_color("font_color", type, AMBER)
		t.set_color("font_outline_color", type, Color.TRANSPARENT)
		t.set_color("font_shadow_color", type, Color.TRANSPARENT)
	t.set_stylebox("normal", "LineEdit", _box(FIELD, BORDER, 9, 3))
	t.set_stylebox("focus", "LineEdit", _outline(CYAN))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", LABEL)
	t.set_color("caret_color", "LineEdit", AMBER)
	t.set_color("selection_color", "LineEdit", Color("16678a"))
	for type in ["CheckBox", "CheckButton"]:
		for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(key, type, TEXT)
	t.set_stylebox("focus", "RichTextLabel", _outline(CYAN))
	t.set_stylebox("scroll", "VScrollBar", _box(Color("06131f"), Color("243c4c"), 7, 0))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(state, "VScrollBar", _box(Color("3a586d") if state == "grabber" else Color("49788c"), BORDER, 6, 5))
	_theme = t
	return t


## Editors also use multiline text fields, steppers, drop-down menus
## and a strip of mutually exclusive drawing tools.
static func workshop() -> Theme:
	if _workshop:
		return _workshop
	var t := sheet().duplicate() as Theme
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "DimLabel", LABEL)
	t.set_color("font_color", "MenuList", TEXT)
	t.set_color("font_selected_color", "MenuList", Color.WHITE)
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, _box(FIELD, BORDER, 7, 4))
		t.set_stylebox("focus", type, _outline(CYAN))
		t.set_stylebox("read_only", type, _box(Color("142837"), Color("2a4352"), 7, 4))
		t.set_color("font_color", type, TEXT)
		t.set_color("font_placeholder_color", type, LABEL)
		t.set_color("font_readonly_color", type, LABEL)
		t.set_color("font_uneditable_color", type, LABEL)
		t.set_color("caret_color", type, AMBER)
		t.set_color("selection_color", type, Color("16678a"))
		t.set_color("clear_button_color", type, LABEL)
		t.set_color("clear_button_color_pressed", type, AMBER)
	t.set_stylebox("normal", "SpinBox", _box(FIELD, BORDER, 6, 3))
	for part in ["up", "down"]:
		for state: String in ["", "_hovered", "_pressed", "_disabled"]:
			var hot := state == "_hovered" or state == "_pressed"
			t.set_stylebox(part + "_background" + state, "SpinBox", _box(Color("32647c") if hot else FACE, BORDER))
			var suffix := "_hover" if state == "_hovered" else state
			t.set_icon(part + suffix, "SpinBox", UITheme.arrow_icon(part, LABEL if state == "_disabled" else TEXT, 9))
	t.set_icon("arrow", "OptionButton", UITheme.arrow_icon("down", TEXT, 10))
	t.set_constant("arrow_margin", "OptionButton", 8)
	t.set_stylebox("panel", "PopupMenu", _box(INK, BORDER, 5, 4))
	t.set_stylebox("panel", "PopupPanel", _box(Color("102332"), BORDER, 3, 3))
	t.set_stylebox("hover", "PopupMenu", _box(Color("174b64"), CYAN))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_disabled_color", "PopupMenu", Color("718797"))
	t.set_color("font_separator_color", "PopupMenu", CYAN)
	t.set_color("font_accelerator_color", "PopupMenu", LABEL)
	_keys(t, "SegmentButton")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := t.get_stylebox(state, "SegmentButton").duplicate() as StyleBoxFlat
		style.content_margin_left = 6
		style.content_margin_right = 6
		if state.contains("pressed"):
			style.border_color = AMBER
			style.border_width_bottom = 3
		t.set_stylebox(state, "SegmentButton", style)
	_workshop = t
	return t


static func _outline(line: Color) -> StyleBoxFlat:
	var box := _box(Color.TRANSPARENT, line)
	box.draw_center = false
	box.set_expand_margin_all(1.0)
	return box


static func _keys(t: Theme, type: String) -> void:
	var tab := type == "TabButton"
	var h := 10 if type in ["Button", "OptionButton", "MenuButton"] else 14
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var down := state.contains("pressed")
		var hot := state.contains("hover")
		var color := FACE if not tab else Color("172f40")
		var line := BORDER
		var text := TEXT
		if state == "disabled":
			color = Color("142837")
			line = Color("2a4352")
			text = Color("718797")
		elif down:
			color = Color("174b64")
			line = CYAN
			text = Color.WHITE
		elif hot:
			color = Color("33576a")
			line = CYAN
		var style := _box(color, line, h, 3)
		if tab and down:
			style.border_color = AMBER
			style.set_border_width_all(0)
			style.border_width_bottom = 3
		t.set_stylebox(state, type, style)
		var suffix := "" if state == "normal" else "_" + state
		t.set_color("font" + suffix + "_color", type, text)
	t.set_color("font_focus_color", type, TEXT)
	t.set_stylebox("focus", type, _outline(AMBER))


static func primary(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := Color("e5aa47") if state.contains("pressed") else Color("ffdc8e") if state == "hover" else AMBER
		button.add_theme_stylebox_override(state, _box(face, Color("ffe3a2"), 14, 4))
		var suffix := "" if state == "normal" else "_" + state
		button.add_theme_color_override("font" + suffix + "_color", INK)
	button.add_theme_stylebox_override("focus", _outline(Color.WHITE))
	button.add_theme_color_override("font_focus_color", INK)


static func section(value: String) -> String:
	return "[color=#7ad7ec][b]%s[/b][/color]" % value.to_upper()
