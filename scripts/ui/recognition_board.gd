extends VBoxContainer
## A second plate in the public reference book. Only catalogue specs enter
## this control. A contact's identity and the live simulation are not inputs.

## A short, labelled scale for each orthographic plate. The class length
## calibrates the model. Turning the model changes its projected footprint.
class ScaleBar extends Control:
	var metres := 0.0
	var pixels := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func measure(mpp: float) -> void:
		visible = mpp > 0.0
		if not visible:
			return
		var limit := clampf(size.x * 0.29, 56.0, 118.0) * mpp
		var decade := pow(10.0, floorf(log(limit) / log(10.0)))
		metres = decade * (5.0 if limit >= decade * 5.0 else (2.0 if limit >= decade * 2.0 else 1.0))
		pixels = metres / mpp
		queue_redraw()

	func _draw() -> void:
		if metres <= 0.0:
			return
		var origin := Vector2(14, size.y - 14)
		var ink := Color("ddecf2")
		var label := "%d m" % roundi(metres) if metres >= 1.0 else "%.1f m" % metres
		var width := maxf(pixels, 38.0)
		draw_rect(Rect2(origin - Vector2(6, 24), Vector2(width + 12, 30)), Color(0.04, 0.1, 0.15, 0.68))
		draw_line(origin, origin + Vector2(pixels, 0), ink, 1.5)
		for i in 3:
			var p := origin + Vector2(pixels * i * 0.5, 0)
			draw_line(p, p - Vector2(0, 3 if i == 1 else 5), ink, 1.5)
		draw_string(UITheme.data_font(), origin - Vector2(0, 8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)


class Plate extends VBoxContainer:
	var caption := Label.new()
	var ruler := ScaleBar.new()

	func setup(model: ModelStage) -> void:
		size_flags_horizontal = SIZE_EXPAND_FILL
		size_flags_vertical = SIZE_EXPAND_FILL
		caption.theme_type_variation = "MenuLabel"
		caption.add_theme_color_override("font_color", UITheme.INK)
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.clip_text = true
		caption.mouse_filter = MOUSE_FILTER_PASS
		add_child(caption)
		var frame := PanelContainer.new()
		frame.theme_type_variation = "BevelFrame"
		frame.size_flags_vertical = SIZE_EXPAND_FILL
		add_child(frame)
		frame.add_child(model)
		model.add_child(ruler)
		ruler.hide()

	func describe(spec: PlatformSpec, held: bool) -> void:
		caption.show()
		var era := "1990" if spec.id.begins_with(DataDB.COLD_WAR_PREFIX) else "2027"
		var title := "PINNED   " if held else ""
		title += "%s   ·   %.1f m" % [spec.short_name, spec.length_m]
		if not spec.nation.is_empty():
			title += "   ·   " + spec.nation
		caption.text = title + " " + era
		caption.tooltip_text = spec.display_name + "  ·  " + caption.text


var pinned: PlatformSpec
var current: PlatformSpec
var stage := ModelStage.new()
var reference: ModelStage
var _pair := BoxContainer.new()
var _active: Plate
var _held: Plate
var _lead := HBoxContainer.new()
var _guide := Label.new()
var _same := CheckBox.new()


func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_child(_lead)
	_lead.hide()
	_guide.theme_type_variation = "HeaderLabel"
	_guide.add_theme_color_override("font_color", UITheme.INK_BLUE)
	_guide.size_flags_horizontal = SIZE_EXPAND_FILL
	_guide.clip_text = true
	_lead.add_child(_guide)
	_same.text = "SAME SCALE"
	_same.tooltip_text = "Approximate scale from the listed lengths. Clear to fit each model independently."
	_same.button_pressed = true
	_same.toggled.connect(func(_on: bool) -> void: _sync())
	_lead.add_child(_same)
	_pair.size_flags_vertical = SIZE_EXPAND_FILL
	_pair.add_theme_constant_override("separation", 8)
	add_child(_pair)
	_active = _panel(stage)
	stage.framed.connect(_sync)
	_active.caption.hide()


func _panel(model: ModelStage) -> Plate:
	var panel := Plate.new()
	_pair.add_child(panel)
	panel.setup(model)
	return panel


func pin(spec: PlatformSpec) -> void:
	pinned = spec
	# Create no second world until the first comparison.
	if reference == null:
		reference = ModelStage.new()
		reference.gesture_target = stage
		reference.tooltip_text = stage.tooltip_text
		reference.custom_minimum_size = Vector2(128, 80)
		_held = _panel(reference)
		_pair.move_child(_held, 0)
		reference.resized.connect(_sync)
	_same.set_pressed_no_signal(true)
	show_platform(spec)


func release() -> void:
	if pinned == null:
		return
	pinned = null
	_held.hide()
	reference.show_asset("")
	_lead.hide()
	_active.show()
	_active.caption.hide()
	_active.ruler.hide()
	_held.ruler.hide()
	stage.reset_framing()


func show_platform(spec: PlatformSpec) -> void:
	current = spec
	if pinned == null:
		return
	var two := current != null and current != pinned
	_lead.show()
	_guide.text = "LINKED VIEWS" if two else "SELECT ANOTHER PLATFORM"
	_same.visible = two
	_held.visible = current != pinned
	_active.visible = current != null
	# Avoid drawing the same model twice while the player types.
	if _held.visible:
		reference.show_asset(pinned.id)
		_held.describe(pinned, true)
	else:
		reference.show_asset("")
	if _active.visible:
		_active.describe(current, not two)
	_sync()


func _sync() -> void:
	if pinned == null:
		return
	if not _held.visible:
		_active.ruler.measure(stage.use_scale(0.0, pinned.length_m))
		return
	reference.follow_view(stage)
	if current == null:
		_held.ruler.measure(reference.use_scale(0.0, pinned.length_m))
		return
	# Give wings and hulls the full width in their long projections.
	var aircraft := pinned.domain == "air" and current.domain == "air"
	var hulls := pinned.domain in ["surface", "subsurface"] and current.domain in ["surface", "subsurface"]
	var stacked := stage.framing_preset in ["profile", "front"] if aircraft else not (hulls and stage.framing_preset == "front")
	if _pair.vertical != stacked:
		_pair.vertical = stacked
	var active_fit := stage.fitted_scale(current.length_m)
	var held_fit := reference.fitted_scale(pinned.length_m)
	_same.disabled = active_fit <= 0.0 or held_fit <= 0.0
	var scale_m := 0.0
	if _same.button_pressed and not _same.disabled:
		scale_m = maxf(active_fit, held_fit)
	_active.ruler.measure(stage.use_scale(scale_m, current.length_m))
	_held.ruler.measure(reference.use_scale(scale_m, pinned.length_m))


func recognition_text() -> String:
	var lines := PackedStringArray()
	for item: PlatformSpec in [pinned, current]:
		if item == null:
			continue
		lines.append(UITheme.section_bb(item.short_name, true))
		lines.append("[b]%s[/b]" % item.display_name)
		lines.append(item.role)
		if not item.recognition_note.is_empty():
			lines.append("\n" + item.recognition_note)
		lines.append("")
		if current == pinned:
			break
	return "\n".join(lines)
