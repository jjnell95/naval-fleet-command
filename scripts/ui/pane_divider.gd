class_name PaneDivider
extends Control
## The horizontal sash between the command strip and the three lower panes.
## Track a line while dragging. Resize the chart and the 3D render target once, on release.

# The draggable sash is five pixels deeper than the old bevel. Preserve
# the opening chart height on a 1600 × 900 desk, including after reset.
const DEFAULT_SHARE := 0.684
const MIN_SHARE := 0.50
const MAX_SHARE := 0.78

@onready var _top: Control = %Upper
@onready var _bottom: Control = %BottomStrip
var share := DEFAULT_SHARE
var _held := false
var _hover := false
var _origin_y := 0.0
var _offset := 0.0


func _ready() -> void:
	tooltip_text = "Drag to resize the panes. Double-click for the original layout."
	mouse_default_cursor_shape = Control.CURSOR_VSIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_input(false)
	mouse_entered.connect(func() -> void: _hover = true; queue_redraw())
	mouse_exited.connect(func() -> void: _hover = false; queue_redraw())
	visibility_changed.connect(cancel_drag)
	get_viewport().size_changed.connect(cancel_drag)
	set_split()


func set_split(value: Variant = DEFAULT_SHARE) -> void:
	cancel_drag()
	share = DEFAULT_SHARE
	if (value is float or value is int) and is_finite(value):
		share = clampf(value, MIN_SHARE, MAX_SHARE)
	_top.size_flags_stretch_ratio = share / (1.0 - share)


func drag_pending() -> bool:
	return _held


func cancel_drag() -> void:
	if _held:
		_held = false
		set_process_input(false)
		z_index = 0
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_drag()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_drag()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			cancel_drag()
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		if event.canceled:
			cancel_drag()
			return
		var y: float = (get_global_transform_with_canvas() * event.position).y
		if event.pressed:
			if event.double_click:
				set_split()
				return
			_origin_y = y
			_offset = 0.0
			_held = true
			set_process_input(true)
			z_index = 1
			queue_redraw()
		elif _held:
			if absf(y - _origin_y) >= 1.0:
				set_split(_height_for(y) / (_top.size.y + _bottom.size.y))
			else:
				cancel_drag()
	elif event is InputEventMouseMotion and _held:
		accept_event()
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			cancel_drag()
			return
		_offset = _height_for((get_global_transform_with_canvas() * event.position).y) - _top.size.y
		queue_redraw()


func _height_for(y: float) -> float:
	var total := _top.size.y + _bottom.size.y
	var lower := maxf(_top.get_combined_minimum_size().y, total * MIN_SHARE)
	var upper := minf(total - _bottom.get_combined_minimum_size().y, total * MAX_SHARE)
	return clampf(_top.size.y + y - _origin_y, lower, upper)


func _draw() -> void:
	var active := _hover or _held
	var ink := Color("21384f") if active else Color("657991")
	draw_rect(Rect2(Vector2.ZERO, size), Color("a5c6dd") if active else Color("b8c4d1"))
	draw_rect(Rect2(0, 0, size.x, 1), BevelFrame.COL_HIGHLIGHT)
	draw_rect(Rect2(0, size.y - 1, size.x, 1), ink)
	for i in range(-6, 7):
		var x := roundf(size.x * 0.5) + 5 * i
		draw_rect(Rect2(x, 2, 2, size.y - 4), ink)
		draw_rect(Rect2(x + 2, 2, 1, size.y - 4), Color.WHITE)
	if _held:
		var cy := roundf(_offset + size.y * 0.5)
		draw_rect(Rect2(0, cy - 2, size.x, 4), Color("0e2033"))
		draw_rect(Rect2(0, cy - 1, size.x, 2), Color("73d9ff"))
