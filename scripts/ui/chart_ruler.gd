class_name ChartRuler
extends RefCounted
## A temporary pair of dividers. Only chart positions are sampled. Measuring
## through symbols, changing the hook or moving the view cannot move an end.

const INK := Color("071d2e")
const GOLD := Color("ffdc7e")
const SIZE := 13

var start_nm := Vector2.INF
var end_nm := Vector2.INF
var press_nm := Vector2.INF


func clear() -> void:
	start_nm = Vector2.INF
	end_nm = Vector2.INF
	press_nm = Vector2.INF


func waiting_for_end() -> bool:
	return start_nm.is_finite() and not end_nm.is_finite()


## Commit only on release. Leaving the chart or losing focus mid-drag
## must leave a previously completed measurement unchanged.
func place(at: Vector2, dragged: bool) -> void:
	if waiting_for_end():
		end_nm = at
	else:
		start_nm = press_nm
		end_nm = at if dragged else Vector2.INF


func hint(compact := false) -> String:
	if end_nm.is_finite():
		return reading(start_nm, end_nm, compact) + (" [Esc]" if compact else "   [Esc]")
	if waiting_for_end():
		return "End point [Esc]" if compact else "RULER   End point   [Esc]"
	return "Click twice [Esc]" if compact else "Drag or click twice   [Esc]"


static func reading(a: Vector2, b: Vector2, compact := false) -> String:
	var distance := a.distance_to(b)
	if distance < 0.00001:
		return "0 nmi"
	var step := 0.001 if distance < 1.0 else (0.01 if distance < 10.0 else 0.1)
	var length := ChartReadout.format_nmi(snappedf(distance, step)) if distance >= step else "<0.001 nmi"
	return length + (" " if compact else "   •   ") + Geo.format_bearing(Geo.bearing_deg(a, b)) + "°T"


static func plate(area: Rect2, a: Vector2, b: Vector2, width: float) -> Rect2:
	var room := area.grow(-5.0)
	var size := Vector2(minf(width, room.size.x), 24.0)
	var normal := (b - a).normalized().orthogonal()
	if normal.y > 0:
		normal = -normal
	var offset := normal * (normal.abs().dot(size) * 0.5 + 11.0)
	var middle := (a + b - size) * 0.5
	var corner := middle + offset
	if not room.encloses(Rect2(corner, size)):
		corner = middle - offset
	return Rect2(corner.round().clamp(room.position, room.end - size), size)


func draw(canvas: CanvasItem, chart: TacticalMap) -> void:
	var dragging := chart._drag_mode == TacticalMap.DragMode.RULER
	var start := press_nm if dragging and not waiting_for_end() else start_nm
	if not start.is_finite():
		return
	var end := end_nm
	if dragging or waiting_for_end():
		end = chart.screen_to_world(chart._mouse) if chart._mouse_inside and chart._chart_accepts_point(chart._mouse) else Vector2.INF
	var a := chart.world_to_screen(start)
	var bounds := chart.unobstructed_chart_rect()
	if not end.is_finite() or start == end:
		if bounds.has_point(a):
			_pin(canvas, a)
		return
	var b := chart.world_to_screen(end)
	var clipped := TacticalMap.visible_dash_segment(a, b, bounds, 0.0)
	if clipped.is_empty() or bounds.size.x < 48.0 or bounds.size.y < 36.0:
		return
	var lo := clipped[0]
	var hi := clipped[1]
	var dir := (b - a).normalized()
	var side := dir.orthogonal()
	_stroke(canvas, lo, hi)
	# Long divisions agree with the scale bar. Compute the first visible
	# tick directly, even if the start of the measurement is off screen.
	var half_step := 0.5 * ChartReadout.scale_step_nm(chart.ppn) * chart.ppn
	var first := maxi(1, ceili(a.distance_to(lo) / half_step))
	var last := floori((a.distance_to(hi) - 6.0) / half_step)
	for i in range(first, last + 1):
		var p := a + dir * (i * half_step)
		var tick := side * (6.0 if i % 2 == 0 else 3.0)
		_stroke(canvas, p - tick, p + tick)
	if bounds.has_point(a):
		_pin(canvas, a)
	if bounds.has_point(b):
		_pin(canvas, b)
	# A chevron shows which direction the bearing is measured, including
	# when both ends are outside the current view.
	if lo.distance_to(hi) > 34.0:
		var tip := hi - dir * 11.0
		_stroke(canvas, tip - dir * 9.0 + side * 5.0, tip)
		_stroke(canvas, tip - dir * 9.0 - side * 5.0, tip)
	var text := reading(start, end)
	var font := chart._readout_font()
	var label := plate(bounds, lo, hi, ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x) + 22.0)
	canvas.draw_rect(label, Color(INK, 0.96))
	canvas.draw_rect(label, GOLD, false, 1.0)
	canvas.draw_string(font, label.position + Vector2(11, 17), text, HORIZONTAL_ALIGNMENT_LEFT, label.size.x - 17, SIZE, GOLD)


static func _stroke(canvas: CanvasItem, a: Vector2, b: Vector2) -> void:
	canvas.draw_line(a, b, INK, 3.25, true)
	canvas.draw_line(a, b, GOLD, 1.25, true)


static func _pin(canvas: CanvasItem, p: Vector2) -> void:
	canvas.draw_circle(p, 5.0, INK)
	canvas.draw_circle(p, 5.0, GOLD, false, 1.5, true)
	canvas.draw_circle(p, 1.5, Color.WHITE)
