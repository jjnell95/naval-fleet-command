extends HBoxContainer
## The editor chart can be expensive to redraw with a full fleet. Only
## this strip of controls needs to change as the cursor crosses the chart.

signal zoom(factor: float)
signal fit

const Desk := preload("res://scripts/ui/operations_style.gd")
var ruler := Control.new()
var position_label := Label.new()
var step_nm := 1.0
var length_px := 1.0


func _init() -> void:
	add_theme_constant_override("separation", 5)
	ruler.custom_minimum_size = Vector2(148, 22)
	ruler.draw.connect(_draw_scale)
	add_child(ruler)
	position_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	position_label.clip_text = true
	position_label.add_theme_font_override("font", UITheme.data_font())
	position_label.add_theme_font_size_override("font_size", 11)
	position_label.add_theme_color_override("font_color", Desk.LABEL)
	add_child(position_label)
	_key("ZoomOut", "−", "Zoom out", func() -> void: zoom.emit(0.8))
	_key("ZoomIn", "+", "Zoom in", func() -> void: zoom.emit(1.25))
	_key("Fit", "FIT", "Fit the mission chart to the window", fit.emit)


func _key(id: String, caption: String, description: String, action: Callable) -> void:
	var key := Button.new()
	key.name = id
	key.text = caption
	key.accessibility_name = description
	key.tooltip_text = description
	key.focus_mode = Control.FOCUS_ALL
	key.pressed.connect(action)
	add_child(key)


func set_scale_nm(ppn: float) -> void:
	# Keep room beside the scale for its unit and a four-digit length.
	step_nm = ChartReadout.scale_step_nm(ppn * 1.5)
	length_px = step_nm * ppn
	ruler.queue_redraw()


func _draw_scale() -> void:
	var y := floorf(ruler.size.y * 0.5)
	ChartInstruments.scale_bar(ruler, Vector2(2, y - 2), length_px)
	ruler.draw_string(UITheme.data_font(), Vector2(length_px + 9, y + 4), ChartReadout.format_nmi(step_nm),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Desk.TEXT)


func show_position(where: Vector2, map: Dictionary, pointer: bool) -> void:
	var offset := ChartReadout.format_offset(where)
	var coordinates := offset
	if map.has("anchor_lat") and map.has("anchor_lon"):
		var ll := Geo.world_to_latlon(where, float(map.anchor_lat), float(map.anchor_lon))
		if absf(ll.x) <= 90.0:
			coordinates = ChartReadout.format_position(ll.x, wrapf(ll.y, -180.0, 180.0))
	var value := ("CURSOR   " if pointer else "CENTRE   ") + coordinates
	if value != position_label.text:
		position_label.text = value
	position_label.tooltip_text = value if coordinates == offset else value + "\n" + offset
