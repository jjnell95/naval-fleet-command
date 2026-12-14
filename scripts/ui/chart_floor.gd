class_name ChartFloor
extends ChartLayer
## The sea floor, drawn behind the chart: stepped depth bands with the baked sea-floor relief, and,
## beyond the scenario's coastline polygons, the raster's own land in the same hypsometric tint, so
## the chart runs edge to edge with no clip line (chart_floor.gdshader). One rect, one material:
## panning and zooming change a few uniforms and nothing else. With no raster under the chart it
## paints the uniform floor (or deep water) with the same grain.
##
## Presentation only. It reads Bathymetry, ChartRelief and the scenario's charted box.

const SHADER := preload("res://scripts/ui/chart_floor.gdshader")
## Scenario polygons are clipped at, or a little inside, their charted box. Within this margin of
## the box's edge the raster keeps its own land as well, so a polygon that stops short of the edge
## never leaves a sliver of water between itself and the raster's land beyond.
const CLIP_MARGIN_NM := 2.0

## The scenario whose charted box this floor honours. Taken from `map` when there is one.
var simulation: Simulation
var _charted_key := ""
var _charted := Rect2()  # world rect covered by the scenario's coastline polygons


func _shader() -> Shader:
	return SHADER


## True when a regional raster lies under the chart (rather than a uniform or unknown floor).
func active() -> bool:
	return Bathymetry.active and ChartRelief.region_rasters(Bathymetry.region).get("depth") != null


func _process(delta: float) -> void:
	if map != null:
		simulation = map.simulation
	var key := "%d:%d:%d" % [Bathymetry.generation, Terrain.generation, simulation.get_instance_id() if simulation != null else 0]
	if key != _charted_key:
		_charted_key = key
		_charted = charted_box(simulation)
		queue_redraw()
	super(delta)


## The world rect whose coast the scenario's polygons own, or an empty rect when the raster owns
## the coast everywhere (no polygons at all).
static func charted_box(sim: Simulation) -> Rect2:
	if Terrain.is_empty():
		return Rect2()
	var stated := stated_charted_box(sim)
	# Polygons with no stated box own the coast wherever they reach.
	return stated if stated.has_area() else Terrain.bounds


## The box the scenario states in map.charted_nm, or an empty rect when it states none. Only a
## stated box has clip edges: the polygons' own bounds are real coast all the way round.
static func stated_charted_box(sim: Simulation) -> Rect2:
	if Terrain.is_empty() or sim == null:
		return Rect2()
	return charted_bounds(sim.scenario)


static func charted_bounds(sc: Dictionary) -> Rect2:
	var box = sc.get("map", {}).get("charted_nm", [])
	if typeof(box) != TYPE_ARRAY or box.size() != 4:
		return Rect2()
	return Rect2(float(box[0]), float(box[1]), float(box[2]) - float(box[0]), float(box[3]) - float(box[1]))


## Where the polygons own the coast: the charted box less the clip margin, inside which the raster
## keeps its own land because the polygons often stop short of the box. Empty when too small.
func owned_rect() -> Rect2:
	return within_margin(_charted)


static func within_margin(box: Rect2) -> Rect2:
	var owned := box.grow(-CLIP_MARGIN_NM)
	return owned if owned.size.x > 0.0 and owned.size.y > 0.0 else Rect2()


func _draw() -> void:
	if not _update_material(true):
		return
	_material.set_shader_parameter("view_origin_nm", local_to_world(Vector2.ZERO))
	_material.set_shader_parameter("nm_per_px", 1.0 / maxf(px_per_nm, 0.0001))
	_material.set_shader_parameter("charted_uv", charted_uv(owned_rect(), Bathymetry.world_rect()))
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)


static func charted_uv(owned: Rect2, world: Rect2) -> Vector4:
	var box := Vector4(-10.0, -10.0, -9.0, -9.0)
	if owned.has_area() and world.has_area():
		var a := _to_uv(Vector2(owned.position.x, owned.end.y), world)
		var b := _to_uv(Vector2(owned.end.x, owned.position.y), world)
		box = Vector4(a.x, a.y, b.x, b.y)
	return box


static func _to_uv(w: Vector2, world: Rect2) -> Vector2:
	return Vector2((w.x - world.position.x) / world.size.x, (world.end.y - w.y) / world.size.y)


## World rectangle whose coastline comes from polygons.
func charted_rect() -> Rect2:
	return _charted
