class_name ChartBox
extends RefCounted
## The outline, count and final selection all use the part of the rectangle
## that is on the chart. At overview scale a group's badge is its one symbol.

const FONT := 12
const MARGIN := 5.0

## Capture only the displayed centres and counts while the chart lays out the
## symbols. Pointer motion never needs to walk the roster or rebuild groups.
var _centres := PackedVector2Array()
var _totals := PackedInt32Array()
var _new := PackedInt32Array()
var _existing := 0


func capture(chart: TacticalMap, units: Array[Unit], groups: Dictionary, members: Dictionary) -> void:
	_centres.clear()
	_totals.clear()
	_new.clear()
	_existing = chart.selected.size()
	var kept := {}
	for u in chart.selected:
		kept[u] = true
	for u in units:
		if members.has(u) and not groups.has(u):
			continue
		var at := chart.world_to_screen(SubmarineComms.reported_position(u)).round()
		if not Rect2(Vector2.ZERO, chart.size).has_point(at):
			continue
		_centres.append(at)
		if groups.has(u):
			var extra := 0
			for ship: Unit in groups[u]:
				if not kept.has(ship):
					extra += 1
			_totals.append(groups[u].size())
			_new.append(extra)
		else:
			_totals.append(1)
			_new.append(0 if kept.has(u) else 1)


func count_in(box: Rect2, additive: bool) -> int:
	var result := _existing if additive else 0
	var counts := _new if additive else _totals
	for i in _centres.size():
		if box.has_point(_centres[i]):
			result += counts[i]
	return result


static func visible_box(chart: TacticalMap, box: Rect2) -> Rect2:
	return box.abs().intersection(Rect2(Vector2.ZERO, chart.size))


## Re-evaluate on release. A ship can leave the group during a running watch.
static func selection(chart: TacticalMap, box: Rect2, additive: bool) -> Array[Unit]:
	var result: Array[Unit] = []
	var seen := {}
	if additive:
		result.append_array(chart.selected)
		for u in result:
			seen[u] = true
	var visible := visible_box(chart, box)
	if not visible.has_area():
		return result
	var units := chart._own_units()
	var groups := FleetOverview.own(units, chart.ppn)
	var members := FleetOverview.members(groups)
	for u in units:
		if members.has(u) and not groups.has(u):
			continue
		var at := chart.world_to_screen(SubmarineComms.reported_position(u)).round()
		if not visible.has_point(at):
			continue
		if groups.has(u):
			for ship: Unit in groups[u]:
				if not seen.has(ship):
					result.append(ship)
		elif not seen.has(u):
			result.append(u)
	return result


func caption(chart: TacticalMap, box: Rect2, zoom: bool, additive: bool) -> String:
	if zoom:
		return "ZOOM   %.1f × %.1f NM" % [box.size.x / chart.ppn, box.size.y / chart.ppn]
	var count := count_in(box, additive)
	if additive:
		return "ADD   +%d   ·   %d TOTAL" % [count - _existing, count]
	return "SELECT   %d %s" % [count, "PLATFORM" if count == 1 else "PLATFORMS"]


static func plate(bounds: Vector2, box: Rect2, width: float) -> Rect2:
	var w := minf(width, maxf(1.0, bounds.x - 2 * MARGIN))
	var x := clampf(box.position.x, MARGIN, bounds.x - MARGIN - w)
	var y := box.position.y - 26.0
	if y < MARGIN:
		y = minf(box.end.y + 5.0, bounds.y - MARGIN - 21.0)
	return Rect2(roundf(x), roundf(y), w, 21.0)


func draw(canvas: CanvasItem, chart: TacticalMap, from: Vector2, to: Vector2, zoom: bool, additive: bool) -> void:
	var r := visible_box(chart, Rect2(from, to - from))
	if not r.has_area():
		return
	var ink := Color("031629")
	var color := TacticalMap.COL_FRIENDLY if zoom else TacticalMap.COL_BOX
	canvas.draw_rect(r, Color(color, 0.10))
	canvas.draw_rect(r, Color(ink, 0.78), false, 3.0)
	canvas.draw_rect(r, color, false, 1.0)
	# Short bright ticks make the corners distinct over coastlines and tracks.
	var tick := minf(9.0, minf(r.size.x, r.size.y) * 0.33)
	for dx in [-1, 1]:
		for dy in [-1, 1]:
			var p := Vector2(r.position.x if dx > 0 else r.end.x, r.position.y if dy > 0 else r.end.y)
			canvas.draw_line(p, p + Vector2(tick * dx, 0), color, 3.0)
			canvas.draw_line(p, p + Vector2(0, tick * dy), color, 3.0)
	var text := caption(chart, r, zoom, additive)
	var panel := plate(chart.size, r, ceilf(chart._text_width(text, FONT)) + 18.0)
	canvas.draw_rect(panel, Color(ink, 0.96))
	canvas.draw_rect(panel, color, false, 1.0)
	canvas.draw_string(chart._readout_font(), panel.position + Vector2(9, 15), text, HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 12, FONT, Color.WHITE)
