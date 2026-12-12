extends Control
## North-up preview, fitted to the selected ship, its actual route and the
## proposed station approach. No contact or other ship is drawn.
const ORDER_COLOR := Color("ffde69")
var proposed := PackedVector2Array()
var _ship: Unit
var _station: MissionObjective
var _meshes := {}
var _box := Rect2()
var _view := Transform2D.IDENTITY
var _scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func reset() -> void:
	_meshes.clear()
	plot(null, null, PackedVector2Array())


func plot(ship: Unit, station: MissionObjective, route: PackedVector2Array) -> void:
	_ship = ship
	_station = station
	proposed = route
	if ship != null:
		_box = Rect2(ship.position, Vector2.ZERO).grow(0.35)
		for point in ship.waypoints:
			_box = _box.expand(point)
		for point in route:
			_box = _box.expand(point)
		if station != null:
			_box = _box.merge(Rect2(station.center, Vector2.ZERO).grow(station.radius_nm))
	queue_redraw()


func _at(point: Vector2) -> Vector2:
	return _view * Vector2(point.x, -point.y)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UITheme.CHART_SEA)
	if _ship == null or minf(size.x, size.y) < 72.0:
		return
	_scale = minf((size.x - 64) / _box.size.x, (size.y - 64) / _box.size.y)
	var centre := _box.get_center() * Vector2(1, -1)
	_view = Transform2D(Vector2.RIGHT * _scale, Vector2.DOWN * _scale, size * 0.5 - centre * _scale)
	var visible_area := Rect2(_box.get_center() - size * 0.5 / _scale, size / _scale)
	for land: Landmass in Terrain.landmasses:
		if not visible_area.intersects(land.bounds):
			continue
		if not _meshes.has(land):
			_meshes[land] = ChartMesh.build(land.points)
		var edge := PackedVector2Array()
		for p in land.points:
			edge.append(_at(p))
		edge.append(edge[0])
		draw_polyline(edge, UITheme.CHART_SHALLOW, 6.0, true)
		if _meshes[land] != null:
			draw_mesh(_meshes[land], null, _view, UITheme.CHART_LAND)
		draw_polyline(edge, UITheme.CHART_COAST, 1.0, true)
	var step := ChartReadout.scale_step_nm(_scale * 2.4)
	var spacing := maxf(10.0, step * _scale)
	var grid := Color(0.72, 0.86, 1.0, 0.15)
	var offset := _view.origin.posmod(spacing)
	for i in ceili(size.x / spacing):
		var x := offset.x + spacing * i
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
	for i in ceili(size.y / spacing):
		var y := offset.y + spacing * i
		draw_line(Vector2(0, y), Vector2(size.x, y), grid)
	var font := UITheme.data_font()
	var origin := _at(_ship.position)
	if _station != null:
		var goal := _at(_station.center)
		var radius := maxf(5.0, _station.radius_nm * _scale)
		draw_circle(goal, radius, Color(ORDER_COLOR, 0.12))
		draw_arc(goal, radius, 0, TAU, 72, ORDER_COLOR, 1.5, true)
		var label := _station.chart_label
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var xy := Vector2(clampf(goal.x - width * 0.5, 8, size.x - width - 8), goal.y - radius - 6)
		draw_string(font, xy, label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 12, ORDER_COLOR)
	var here := origin
	for p in _ship.waypoints:
		draw_line(here, _at(p), Color.WHITE, 1.5, true)
		here = _at(p)
		draw_circle(here, 3, Color.WHITE)
	here = origin
	for p in proposed:
		draw_dashed_line(here, _at(p), ORDER_COLOR, 2, 5)
		here = _at(p)
		draw_circle(here, 3, ORDER_COLOR)
	var color := TacticalMap.COL_FRIENDLY
	var heading := Geo.heading_to_vector(_ship.heading_deg) * Vector2(1, -1)
	draw_line(origin, origin + heading * 19.0, color, 2.0, true)
	draw_circle(origin, 7, UITheme.CHART_SEA)
	draw_arc(origin, 7, 0, TAU, 36, color, 2, true)
	draw_rect(Rect2(origin - Vector2(3, 3), Vector2(6, 6)), color)
	draw_string(font, Vector2(12, 21), _ship.callsign, HORIZONTAL_ALIGNMENT_LEFT, size.x - 50, 13, color)
	draw_string(font, Vector2(size.x - 22, 21), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	var ruler := Vector2(12, size.y - 15)
	draw_line(ruler, ruler + Vector2(step * _scale, 0), Color.WHITE, 2)
	draw_string(font, ruler + Vector2(step * _scale + 5, 4), ChartReadout.format_nmi(step), HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	UITheme.draw_bevel_frame(self, Rect2(Vector2.ZERO, size))
