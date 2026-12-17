class_name ChartRuler
extends RefCounted
## A temporary ruler. Only chart positions are sampled. Measuring
## through symbols, changing the hook or moving the view cannot move an end.

const INK := Color("071d2e")
const GOLD := Color("ffdc7e")
const SIZE := 13

var start_nm := Vector2.INF
var end_nm := Vector2.INF
var press_nm := Vector2.INF
var _turns := PackedVector2Array()


func clear() -> void:
	start_nm = Vector2.INF
	end_nm = Vector2.INF
	press_nm = Vector2.INF
	_turns.clear()


func waiting_for_end() -> bool:
	return start_nm.is_finite() and not end_nm.is_finite()


## Commit only on release. Leaving the chart or losing focus mid-drag
## must leave a previously completed measurement unchanged.
func place(at: Vector2, dragged: bool, extend := false) -> void:
	if waiting_for_end():
		end_nm = at
	elif extend and end_nm.is_finite():
		if at != end_nm:
			_turns.append(end_nm)
			end_nm = at
	else:
		_turns.clear()
		start_nm = press_nm
		end_nm = at if dragged else Vector2.INF


func undo() -> void:
	if not _turns.is_empty():
		end_nm = _turns[-1]
		_turns.remove_at(_turns.size() - 1)
	elif end_nm.is_finite():
		end_nm = Vector2.INF
	else:
		clear()


func leg_count() -> int:
	return _turns.size() + 1 if end_nm.is_finite() else 0


## Add the lengths before rounding so a long chain of short legs
## doesn't accumulate a whole scale division of rounding error.
func total_nm() -> float:
	if not end_nm.is_finite():
		return 0.0
	var total := 0.0
	var previous := start_nm
	for turn in _turns:
		total += previous.distance_to(turn)
		previous = turn
	return total + previous.distance_to(end_nm)


func hint(compact := false, explain := false) -> String:
	if end_nm.is_finite():
		var last := _turns[-1] if not _turns.is_empty() else start_nm
		var suffix := " [Esc]" if compact else "   [Esc]"
		if explain:
			suffix = "   Shift-click adds a leg" + suffix
		return _caption(last, end_nm, leg_count(), total_nm(), compact) + suffix
	if waiting_for_end():
		return "End point [Esc]" if compact else "RULER   End point   [Esc]"
	return "Click twice [Esc]" if compact else "Drag or click twice   [Esc]"


static func _caption(a: Vector2, b: Vector2, leg: int, distance: float, compact := false) -> String:
	if leg <= 1:
		return reading(a, b, compact)
	var total := "Total " + _length(distance)
	return total if compact else "Leg %d   %s   •   %s" % [leg, reading(a, b), total]


static func _length(distance: float) -> String:
	if distance < 0.00001:
		return "0 nmi"
	var step := 0.001 if distance < 1.0 else (0.01 if distance < 10.0 else 0.1)
	return ChartReadout.format_nmi(snappedf(distance, step)) if distance >= step else "<0.001 nmi"


static func reading(a: Vector2, b: Vector2, compact := false) -> String:
	var distance := a.distance_to(b)
	var length := _length(distance)
	if distance < 0.00001:
		return length
	return length + (" " if compact else "   •   ") + Geo.format_bearing(Geo.bearing_deg(a, b)) + "°T"


static func plate(area: Rect2, a: Vector2, b: Vector2, width: float, path := PackedVector2Array()) -> Rect2:
	var room := area.grow(-5.0)
	var size := Vector2(minf(width, room.size.x), 24.0)
	var normal := (b - a).normalized().orthogonal()
	if normal.y > 0:
		normal = -normal
	var offset := normal * (normal.abs().dot(size) * 0.5 + 11.0)
	# Try either side of the measured leg, then slide along it. A track
	# doubling back on itself should still leave the earlier scale ticks visible.
	var fallback := Rect2()
	for fraction: float in [0.5, 0.33, 0.67]:
		var anchor := a.lerp(b, fraction) - size * 0.5
		for side: Vector2 in [offset, -offset]:
			var corner := (anchor + side).round().clamp(room.position, room.end - size)
			var candidate := Rect2(corner, size)
			if not fallback.has_area():
				fallback = candidate
			if _clear_of_legs(candidate.grow(7.0), path):
				return candidate
	return fallback


static func _clear_of_legs(rect: Rect2, path: PackedVector2Array) -> bool:
	for i in range(1, path.size()):
		if not TacticalMap.visible_dash_segment(path[i - 1], path[i], rect, 0.0).is_empty():
			return false
	return true


## Keep every fixed point in chart space. A new unmodified drag previews
## a replacement. An extended drag previews one leg from the previous pin.
func preview(dragging: bool, extend: bool, cursor: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var adding := dragging and extend and end_nm.is_finite()
	if dragging and not waiting_for_end() and not adding:
		points.append(press_nm)
	elif start_nm.is_finite():
		points.append(start_nm)
		points.append_array(_turns)
		if end_nm.is_finite():
			points.append(end_nm)
	if (dragging or waiting_for_end()) and cursor.is_finite() and (points.is_empty() or cursor != points[-1]):
		points.append(cursor)
	return points


func draw(canvas: CanvasItem, chart: TacticalMap) -> void:
	var dragging := chart._drag_mode == TacticalMap.DragMode.RULER
	var cursor := Vector2.INF
	if (dragging or waiting_for_end()) and chart._mouse_inside and chart._chart_accepts_point(chart._mouse):
		cursor = chart.screen_to_world(chart._mouse)
	var points := preview(dragging, chart._drag_additive, cursor)
	var bounds := chart.unobstructed_chart_rect()
	if points.is_empty() or bounds.size.x < 48.0 or bounds.size.y < 36.0:
		return
	var path := PackedVector2Array()
	var total := 0.0
	var last := PackedVector2Array()
	for i in points.size():
		path.append(chart.world_to_screen(points[i]))
		if i > 0:
			total += points[i - 1].distance_to(points[i])
			last = _draw_leg(canvas, chart, bounds, path[i - 1], path[i])
	for pin in path:
		if bounds.has_point(pin):
			_pin(canvas, pin)
	if last.is_empty():
		return
	var font := chart._readout_font()
	var text := _caption(points[-2], points[-1], points.size() - 1, total)
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 32.0 > bounds.size.x:
		text = _caption(points[-2], points[-1], points.size() - 1, total, true)
	var width := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x) + 22.0
	var label := plate(bounds, last[0], last[1], width, path)
	canvas.draw_rect(label, Color(INK, 0.96))
	canvas.draw_rect(label, GOLD, false, 1.0)
	canvas.draw_string(font, label.position + Vector2(11, 17), text, HORIZONTAL_ALIGNMENT_LEFT, label.size.x - 17, SIZE, GOLD)


func _draw_leg(canvas: CanvasItem, chart: TacticalMap, bounds: Rect2, a: Vector2, b: Vector2) -> PackedVector2Array:
	if a == b:
		return PackedVector2Array()
	var clipped := TacticalMap.visible_dash_segment(a, b, bounds, 0.0)
	if clipped.is_empty():
		return clipped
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
	# A chevron shows which direction the bearing is measured, including
	# when both ends are outside the current view.
	if lo.distance_to(hi) > 34.0:
		var tip := hi - dir * 11.0
		_stroke(canvas, tip - dir * 9.0 + side * 5.0, tip)
		_stroke(canvas, tip - dir * 9.0 - side * 5.0, tip)
	return clipped


static func _stroke(canvas: CanvasItem, a: Vector2, b: Vector2) -> void:
	canvas.draw_line(a, b, INK, 3.25, true)
	canvas.draw_line(a, b, GOLD, 1.25, true)


static func _pin(canvas: CanvasItem, p: Vector2) -> void:
	canvas.draw_circle(p, 5.0, INK)
	canvas.draw_circle(p, 5.0, GOLD, false, 1.5, true)
	canvas.draw_circle(p, 1.5, Color.WHITE)
