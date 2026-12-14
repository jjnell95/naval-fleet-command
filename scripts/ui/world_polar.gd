extends Node3D
## Drifting floes, loose fragments and snow. Build each field on first use.
## The three tiles use different scales, but all are anchored to the chart.
## Departing a tile at one end places a piece outside view at the other.

const SNOW_COUNT := 9600
const FLAKE_BOX_M := 24.0
const FLOE_BOX_M := 4096.0
const BRASH_BOX_M := 512.0
const MAX_HULLS := 4
const ICE := preload("res://scripts/ui/world_ice.gdshader")
const SNOW := preload("res://scripts/ui/world_snowfall.gdshader")

var floes: MultiMeshInstance3D
var brash: MultiMeshInstance3D
var snow: MultiMeshInstance3D
var _ice := 0.0
var _fall := 0.0
var _wind := Vector2.ZERO
var _ceiling := 0.0


func configure(ice: float, flakes: float, wind: Vector2, cloud_base_m: float) -> void:
	_ice = ice
	_fall = flakes
	_wind = wind
	_ceiling = cloud_base_m
	if _ice > 0.0 and floes == null:
		floes = _batch("Floes", ICE, _slab(10), 430, 5, FLOE_BOX_M, 37)
		brash = _batch("Fragments", ICE, _slab(6), 640, 5, BRASH_BOX_M, 71)
	if _fall > 0.0 and snow == null:
		snow = _batch("Snowfall", SNOW, QuadMesh.new(), SNOW_COUNT, 1, FLAKE_BOX_M, 187)
	for field: MultiMeshInstance3D in [floes, brash, snow]:
		if field == null:
			continue
		var amount := _fall if field == snow else _ice
		field.multimesh.visible_instance_count = roundi(field.multimesh.instance_count * amount)
		field.visible = amount > 0.0
	visible = _ice > 0.0 or _fall > 0.0


func _batch(title: String, shader: Shader, mesh: Mesh, packs: int, count: int, extent: float, key: int) -> MultiMeshInstance3D:
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = mesh
	field.instance_count = packs * count
	field.custom_aabb = AABB(Vector3.ONE * -extent, Vector3.ONE * (2.0 * extent))
	var layout := RandomNumberGenerator.new()
	layout.seed = key
	for group in packs:
		var centre := Vector2(layout.randf(), layout.randf())
		# Put most of the large pieces into winding banks. Keep smaller
		# fragments scattered in the open leads between them.
		if extent == FLOE_BOX_M and layout.randf() < 0.76:
			var lane := layout.randi_range(0, 4) * 0.2
			var angle := TAU * (centre.x + lane)
			var turn := 0.065 * sin(2.0 * angle) + 0.025 * sin(4.0 * angle)
			centre.y = lane + turn + layout.randfn(0.0, 0.029)
		var direction := layout.randf() * TAU
		var size := layout.randf_range(0.35, 1.0)
		for chip in count:
			var i := group * count + chip
			field.set_instance_transform(i, Transform3D.IDENTITY)
			var point := centre
			if chip > 0:
				direction += layout.randf_range(1.1, 1.9)
				point += Vector2.from_angle(direction) * layout.randf_range(0.014, 0.035) * size
			var radius := layout.randf() if count == 1 else size * (1.0 if chip == 0 else layout.randf_range(0.12, 0.67))
			field.set_instance_custom_data(i, Color(fposmod(point.x, 1.0), fposmod(point.y, 1.0), radius, layout.randf()))
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("extent", extent)
	var result := MultiMeshInstance3D.new()
	result.name = title
	result.multimesh = field
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	result.material_override = mat
	add_child(result)
	return result


## A snow-covered cap, a thin chipped bevel and a darker waterlogged edge.
## Share the rings across all instances. The shader breaks up the outline.
static func _slab(sides: int) -> ArrayMesh:
	var points := PackedVector3Array([Vector3.UP])
	var faces := PackedInt32Array()
	for ring: Vector2 in [Vector2(0.82, 1.0), Vector2(1.0, 0.68), Vector2(1.02, -1.5)]:
		var start := points.size()
		for i in sides:
			var ray := Vector2.from_angle(i * TAU / sides) * ring.x
			points.append(Vector3(ray.x, ring.y, ray.y))
			var a := start + i
			var b := start + (i + 1) % sides
			if start == 1:
				faces.append_array([0, a, b])
			else:
				faces.append_array([a - sides, a, b, b, b - sides, a - sides])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Only a displayed hull can disturb the ice. Use the nearest four to
## bound the cost regardless of how many ships are in a scenario.
static func channels(eye: Vector3, records: Dictionary) -> PackedVector4Array:
	var paths := PackedVector4Array()
	paths.resize(MAX_HULLS)
	var ranges := PackedFloat32Array()
	ranges.resize(MAX_HULLS)
	ranges.fill(INF)
	for rec: Dictionary in records.values():
		if rec.entry.domain != "surface" or rec.entry.kind not in ["own", "visual"]:
			continue
		var root: Node3D = rec.root
		if not root.visible:
			continue
		var distance := eye.distance_squared_to(root.position)
		if distance >= ranges[-1]:
			continue
		var slot := ranges.bsearch(distance)
		var reach := root.basis.x.normalized() * float(rec.entry.length_m) * 0.5
		paths.insert(slot, Vector4(root.position.x, root.position.z, reach.x, reach.z))
		ranges.insert(slot, distance)
		paths.resize(MAX_HULLS)
		ranges.resize(MAX_HULLS)
	return paths


func place(eye: Vector3, origin: Vector2, clock: float, day: float, records: Dictionary, underwater: bool) -> void:
	visible = not underwater and (_ice > 0.0 or _fall > 0.0)
	if not visible:
		return
	var chart := Vector2(origin.x, -origin.y) * WorldPresentation.NM_TO_M
	if _ice > 0.0:
		var paths := channels(eye, records)
		var drift := chart - _wind.limit_length(15.0) * (clock * 0.012)
		for field: MultiMeshInstance3D in [floes, brash]:
			var extent := FLOE_BOX_M if field == floes else BRASH_BOX_M
			field.position = Vector3(eye.x, 0.0, eye.z)
			var mat := field.material_override as ShaderMaterial
			mat.set_shader_parameter("offset_m", drift.posmod(extent))
			mat.set_shader_parameter("hulls", paths)
	if _fall > 0.0:
		snow.visible = eye.y < _ceiling
		if snow.visible:
			snow.position = eye
			var mat := snow.material_override as ShaderMaterial
			mat.set_shader_parameter("offset_m", (chart - _wind * (clock * 0.44)).posmod(FLAKE_BOX_M))
			mat.set_shader_parameter("clock_s", fmod(clock, 2048.0))
			mat.set_shader_parameter("light", day)
			mat.set_shader_parameter("ceiling_m", _ceiling)
