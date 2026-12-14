class_name ScenarioChart
extends Control
## Terrain behind a mission preview or an editable chart. Keep both
## materials local so a draft can use another region while a game runs.
## Rebuild the mesh for coast edits. Pan and zoom change only its transform.

var scenario: Dictionary = {}
var _coasts: Array[Landmass] = []
var _sea: ColorRect
var _land: MeshInstance2D
var _bathymetry := ShaderMaterial.new()
var _hypsometry := ShaderMaterial.new()
var _source: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true  # a coastline runs past the edge of a chart this small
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


## Keep unfinished coastlines available to the editor. Only complete
## polygons belong to the filled land mesh.
func set_chart_data(sc: Dictionary, coasts: Array[Landmass]) -> void:
	scenario = sc
	_coasts.clear()
	for land: Landmass in coasts:
		if land.valid():
			_coasts.append(land)
	_source = Bathymetry.chart_source(scenario)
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
