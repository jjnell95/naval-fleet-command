extends MultiMeshInstance3D
## One pair of surfaces shared by all visible water impacts. The vertices
## follow the ocean shader. No particle simulation, readback or wall clock.

const MAX_SPLASHES := 12
# Three rows of a 3D transform followed by four custom values.
const STRIDE := 16
const LIFE_S := 10.0
const SPRAYS := 32
const DROPLETS := 208
const SEGMENTS := 9

var patches: Array[Dictionary] = []
var _buffer := PackedFloat32Array()
var _last_update := -INF
var _last_origin := Vector2.INF


func add(nm: Vector2, now: float, size: float) -> void:
	if patches.size() == MAX_SPLASHES:
		patches.pop_front()
	# A visual variation local to the effect. Do not touch the simulation RNG.
	var variation := fposmod(nm.x * 19.7 + nm.y * 31.8 + now * 1.67, 1.0)
	patches.append({"nm": nm, "born": now, "scale": clampf(sqrt(maxf(0.0, size)), 0.52, 1.62), "seed": variation})
	_last_update = -INF


func draw(now: float, origin_nm: Vector2) -> void:
	if patches.is_empty() or (_last_update == now and _last_origin == origin_nm):
		return
	_last_origin = origin_nm
	_last_update = now
	while not patches.is_empty() and now - patches.front().born >= LIFE_S:
		patches.pop_front()
	if patches.is_empty():
		clear()
		return
	if multimesh == null:
		_build()
	visible = true
	for i in patches.size():
		var p := patches[i]
		var at := WorldPresentation.to_world(p.nm, origin_nm, 0.0)
		var off := i * STRIDE
		_buffer[off + 3] = at.x
		_buffer[off + 11] = at.z
		_buffer[off + 12] = (now - p.born) / LIFE_S
		_buffer[off + 13] = p.scale
		_buffer[off + 14] = p.seed
	multimesh.buffer = _buffer
	multimesh.visible_instance_count = patches.size()


func clear() -> void:
	patches.clear()
	if multimesh != null:
		multimesh.visible_instance_count = 0
	visible = false


func _build() -> void:
	name = "SurfaceSpray"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := PlaneMesh.new()
	disc.size = Vector2(2.0, 2.0)
	disc.subdivide_depth = 20
	disc.subdivide_width = 20
	var foam := ShaderMaterial.new()
	foam.shader = preload("res://scripts/ui/world_foam.gdshader")
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, disc.get_mesh_arrays())
	shape.surface_set_material(0, foam)
	# A fan of sheets. Each has a fast leading edge and slower water
	# following it. Gravity bends the streams back into the waves.
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SPRAYS:
		var index := i * (SEGMENTS + 1) * 2
		for j in SEGMENTS + 1:
			for side in 2:
				water.set_uv(Vector2(float(side), float(j) / SEGMENTS))
				water.add_vertex(Vector3(float(i), 0.0, 0.0))
			if j < SEGMENTS:
				for corner in [0, 1, 2, 2, 1, 3]:
					water.add_index(index + j * 2 + corner)
	# Small drops share the spray draw. A positive Y marks a separate
	# droplet so the shader can stretch it along its flight through the air.
	for i in DROPLETS:
		var index := SPRAYS * (SEGMENTS + 1) * 2 + i * 4
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			water.set_uv(corner)
			water.add_vertex(Vector3(float(i + SPRAYS), 1.0, 0.0))
		for corner in [0, 1, 2, 2, 1, 3]:
			water.add_index(index + corner)
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://scripts/ui/world_spray.gdshader")
	mist.render_priority = 1
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water.commit_to_arrays())
	shape.surface_set_material(1, mist)
	# The GPU expands the geometry well beyond its initial positions.
	shape.custom_aabb = AABB(Vector3(-100, -6, -100), Vector3(200, 110, 200))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = shape
	multimesh.instance_count = MAX_SPLASHES
	_buffer.resize(MAX_SPLASHES * STRIDE)
	for i in MAX_SPLASHES:
		for diagonal in [0, 5, 10, 15]:
			_buffer[i * STRIDE + diagonal] = 1.0
