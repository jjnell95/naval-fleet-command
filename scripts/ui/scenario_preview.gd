class_name ScenarioPreview
extends Control
## A small chart of the player's own starting dispositions and the objective area, drawn from
## the scenario JSON. Deliberately shows nothing about the other side: the briefing knows where
## our ships are, not where theirs are. The same two materials draw both this preview
## and the tactical chart. Each binds the region of its own mission.

## The own-force symbols are drawn a little smaller than on the chart; a map name keeps this far
## from the symbol's centre (its frame and heading tick) so it never prints across a ship.
const SYMBOL_SCALE := 0.8
const SYMBOL_CLEAR_PX := (MapSymbols.RADIUS + MapSymbols.HEADING_TICK) * SYMBOL_SCALE
## A map name that would print over the force moves this far up or down, a line at a time, before
## it is left off: the name of the cape the force is rounding still belongs on the chart.
const LABEL_STEP_PX := 13.0
const LABEL_TRIES := 3

var scenario: Dictionary = {}
var _font: Font
var _coasts: Array[Landmass] = []
var _sea: ColorRect
var _land: MeshInstance2D
var _bathymetry := ShaderMaterial.new()
var _hypsometry := ShaderMaterial.new()
var _source: Dictionary = {}
## Only enabled on an author's freshly generated draft. The operations
## desk and all briefings keep the own-side preview.
var author_view := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true  # a coastline runs past the edge of a chart this small
	_font = UITheme.data_font()
	_sea = ColorRect.new()
	_land = MeshInstance2D.new()
	_bathymetry.shader = ChartFloor.SHADER
	_hypsometry.shader = ChartLand.SHADER
	_sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sea.material = _bathymetry
	_sea.show_behind_parent = true
	add_child(_sea)
	_sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_land.material = _hypsometry
	_land.show_behind_parent = true
	add_child(_land)
	_bind_chart()
	resized.connect(_align_chart)


func set_scenario(sc: Dictionary) -> void:
	scenario = sc
	_coasts.clear()
	for entry in scenario.get("terrain", {}).get("land", []):
		var land := Landmass.from_dict(entry)
		if land.valid():
			_coasts.append(land)
	_source = Bathymetry.chart_source(sc)
	if is_node_ready():
		_bind_chart()
	queue_redraw()


func _bind_chart() -> void:
	_sea.visible = not scenario.is_empty()
	_land.mesh = ChartLand.mesh_for(_coasts) if not _coasts.is_empty() else null
	var region: String = _source.get("region", "")
	var world: Rect2 = _source.get("world", Rect2())
	var uniform_m := float(_source.get("uniform_m", -1.0))
	ChartRelief.bind_region(_bathymetry, true, region, world, uniform_m)
	ChartRelief.bind_region(_hypsometry, false, region, world, uniform_m)
	var owned := Rect2()
	if not _coasts.is_empty():
		owned = ChartFloor.charted_bounds(scenario)
		if not owned.has_area():
			owned = _coasts.front().bounds
			for land in _coasts:
				owned = owned.merge(land.bounds)
	_bathymetry.set_shader_parameter("charted_uv", ChartFloor.charted_uv(ChartFloor.within_margin(owned), world))
	_align_chart()


## The sea, coastline, objectives and symbols share this transform. North
## is positive in the scenario and points up (negative Y) on the chart.
func _projection() -> Transform2D:
	var m: Dictionary = scenario.get("map", {})
	var c: Array = m.get("center_nm", [0, 0])
	var ppn := minf(size.x, size.y) / maxf(float(m.get("extent_nm", 200.0)), 1.0) * 0.9
	return Transform2D(Vector2(ppn, 0), Vector2(0, -ppn),
		size * 0.5 + Vector2(-float(c[0]), float(c[1])) * ppn)


func _align_chart() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var projection := _projection()
	var scale_nm := projection.x.x
	var origin := Vector2(-projection.origin.x, projection.origin.y) / scale_nm
	_bathymetry.set_shader_parameter("view_origin_nm", origin)
	_bathymetry.set_shader_parameter("nm_per_px", 1.0 / scale_nm)
	_bathymetry.set_shader_parameter("px_per_nm", scale_nm)
	_hypsometry.set_shader_parameter("px_per_nm", scale_nm)
	_land.scale = Vector2.ONE * scale_nm
	_land.position = projection.origin
	queue_redraw()


func _draw() -> void:
	if scenario.is_empty():
		draw_rect(Rect2(Vector2.ZERO, size), Color("0b2236"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("53778a"), false, 1.0)
		return
	var projection := _projection()
	var ppn := projection.x.x
	for land in _coasts:
		var pts := PackedVector2Array()
		for p in land.points:
			pts.append(projection * p)
		pts.append(pts[0])
		draw_polyline(pts, Color("0d282bcb"), 0.9, true)
	# One grid square is exactly one scale bar. Leave room for both labels even in
	# a compact pane, using the tactical chart's round nautical-mile increments.
	var step_nm := ChartReadout.scale_step_nm(ppn * (2.5 if size.x < 240.0 else 2.0))
	var grid_px := step_nm * ppn
	if grid_px >= 8.0:
		var grid := Color(0.72, 0.86, 1.0, 0.16)
		var origin := projection.origin.posmod(grid_px)
		for i in ceili(size.x / grid_px):
			var x := origin.x + grid_px * i
			draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
		for i in ceili(size.y / grid_px):
			var y := origin.y + grid_px * i
			draw_line(Vector2(0, y), Vector2(size.x, y), grid)
	var layout := label_layout()
	for placed: Dictionary in layout["labels"]:
		_text(placed["point"], placed["text"], 10, Color(1, 1, 1, 0.85))
	for o in scenario.get("objectives", {}).get("victory", []):
		if o.get("type", "") in ["reach_area", "hold_area"]:
			var oc: Array = o.get("center_nm", [0, 0])
			var op := projection * Vector2(float(oc[0]), float(oc[1]))
			draw_arc(op, float(o.get("radius_nm", 5.0)) * ppn, 0.0, TAU, 40, Color.WHITE, 1.0, true)
	for unit: Dictionary in layout["force"]:
		var rival := bool(unit["rival"])
		MapSymbols.draw_symbol(self, unit["point"], TacticalMap.COL_HOSTILE if rival else TacticalMap.COL_FRIENDLY, MapSymbols.Frame.HOSTILE if rival else MapSymbols.Frame.FRIENDLY, unit["domain"], unit["heading"], true, unit["glyph"], _font, SYMBOL_SCALE)
	_text(Vector2(size.x - 20, 22), "N", 12, ChartInstruments.AMBER)
	draw_line(Vector2(size.x - 16, 42), Vector2(size.x - 16, 28), Color.WHITE, 1.5, true)
	draw_line(Vector2(size.x - 16, 28), Vector2(size.x - 20, 34), Color.WHITE, 1.5, true)
	draw_line(Vector2(size.x - 16, 28), Vector2(size.x - 12, 34), Color.WHITE, 1.5, true)
	var start := Vector2(10, size.y - 15)
	var end := start + Vector2(grid_px, 0)
	ChartInstruments.scale_bar(self, start + Vector2(0, -2), grid_px)
	ChartInstruments.rails(self, size, projection.origin, grid_px)
	_text(end + Vector2(6, 4), ChartReadout.format_nmi(step_nm), 10, Color.WHITE)
	# Short training shelves can reduce the pane to 160 px. Keep the legend clear of the ruler.
	var legend_y := size.y - 11 if size.x >= 200.0 else 18.0
	var legend_x := size.x - 77 if size.x >= 200.0 else 10.0
	_text(Vector2(legend_x, legend_y), "BOTH SIDES" if author_view else "OWN FORCE", 10, TacticalMap.COL_FRIENDLY)
	draw_rect(Rect2(Vector2.ZERO, size), Color("53778a"), false, 1.0)


## Where this chart puts the player's own units and the geographic names, in the control's own
## pixels: {"force": [{point, domain, heading, glyph}], "symbols": [Rect2], "labels": [{point,
## text, rect}]}. The force is placed first and its symbols are reserved, so a name never prints
## across a ship; a name that would print over another name or over the force moves a line up or
## down, and is left off only when no nearby line is clear (the chart is small).
func label_layout() -> Dictionary:
	var out := {"force": [], "symbols": [], "labels": []}
	if scenario.is_empty() or _font == null:
		return out
	var m: Dictionary = scenario.get("map", {})
	var projection := _projection()
	var ppn := projection.x.x
	var player: String = scenario.get("player_faction", "BLUE")
	var occupied: Array[Rect2] = [Rect2(size.x - 25, 0, 25, 45)]
	if size.x < 200.0:
		occupied.append(Rect2(7, 6, 78, 16))
	for o in scenario.get("objectives", {}).get("victory", []):
		if o.get("type", "") in ["reach_area", "hold_area"]:
			var oc: Array = o.get("center_nm", [0, 0])
			var op := projection * Vector2(float(oc[0]), float(oc[1]))
			occupied.append(Rect2(op, Vector2.ZERO).grow(float(o.get("radius_nm", 5.0)) * ppn))
	for ud in scenario.get("units", []):
		var rival: bool = ud.get("faction", "BLUE") != player
		if (rival and not author_view) or not ud.has("position_nm"):
			continue
		var p: Array = ud["position_nm"]
		var sp := projection * Vector2(float(p[0]), float(p[1]))
		var spec := DataDB.platform(ud.get("platform", ""))
		out["force"].append({"point": sp, "domain": spec.domain if spec != null else "surface",
			"heading": float(ud.get("heading_deg", 0.0)), "rival": rival,
			"glyph": MapSymbols.category_glyph(spec.category, spec.domain) if spec != null else ""})
		var symbol := Rect2(sp - Vector2.ONE * SYMBOL_CLEAR_PX, Vector2.ONE * SYMBOL_CLEAR_PX * 2.0)
		out["symbols"].append(symbol)
		occupied.append(symbol)
	var label_rect := Rect2(Vector2(7, 7), size - Vector2(14, 32))
	for label: Dictionary in m.get("labels", []):
		var position: Array = label.get("position_nm", [0, 0])
		var anchor := projection * Vector2(float(position[0]), float(position[1]))
		if not label_rect.has_point(anchor):
			continue
		var text := str(label.get("text", ""))
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		if label.get("kind", "land") == "water":
			anchor.x = roundf(anchor.x - width * 0.5)
			if anchor.x < 4.0:
				continue  # a sea name centred on a point near the edge would run off the chart
		for attempt in LABEL_TRIES * 2 + 1:
			# 0, one line down, one line up, two down, two up...
			var dy := LABEL_STEP_PX * floorf((attempt + 1) * 0.5) * (1.0 if attempt % 2 == 1 else -1.0)
			var point := anchor + Vector2(0.0, dy)
			var rect := Rect2(point.x, point.y - 9.0, width, 12.0)
			if not label_rect.encloses(rect):
				continue
			var collides := false
			for other in occupied:
				if other.grow(4.0).intersects(rect):
					collides = true
					break
			if collides:
				continue
			occupied.append(rect)
			out["labels"].append({"point": point, "text": text, "rect": rect})
			break
	return out


## White bold text with a one-pixel black shadow, the chart's text style.
func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(_font, at + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.85 * color.a))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
