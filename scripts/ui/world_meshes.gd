class_name WorldMeshes
## Procedural meshes for the world view that need no asset: the ocean disc, the flat ring
## drawn on the water under a contact, and the graded platform an installation stands on.

const OCEAN_SEGMENTS := 96
const OCEAN_NEAR_M := 6.0
const OCEAN_INNER_RINGS := 68
const OCEAN_RINGS := OCEAN_INNER_RINGS + 36
const OCEAN_STEP_M := 15.0
const OCEAN_FAR_M := 350000.0

## Fixed topology and no material. Each view supplies its own transform,
## weather and lighting on the mesh instance.
static var _sea_disc: ArrayMesh
static var _sea_halves: Array[ArrayMesh] = []


## A disc with evenly spaced rings under the tethered model and its fresh wake.
## A geometric progression here used to step right over whole crests. Use it
## only beyond the subject, where the water flattens into the horizon.
static func ocean(camera: Camera3D = null) -> ArrayMesh:
	if _sea_disc == null:
		_build_ocean()
	if camera == null or camera.projection != Camera3D.PROJECTION_PERSPECTIVE or not camera.is_inside_tree():
		return _sea_disc
	if camera.h_offset != 0.0 or camera.v_offset != 0.0:
		return _sea_disc
	# The disc follows the eye in XZ and swell moves vertices only in Y.
	# At unit depth the four corner rays are forward +/- right / px
	# +/- up / py. If they all point into one half, so does every pixel.
	var lens := camera.get_camera_projection()
	if lens.x.x <= 0.0 or lens.y.y <= 0.0:
		return _sea_disc
	var axes := camera.global_basis
	var forward := -axes.z
	var spread := axes.x.abs() / lens.x.x + axes.y.abs() / lens.y.y
	# Keep a margin near a seam. A steep or very wide shot can need both sides.
	if forward.z > spread.z + 0.02:
		return _sea_halves[0]
	if -forward.x > spread.x + 0.02:
		return _sea_halves[1]
	if -forward.z > spread.z + 0.02:
		return _sea_halves[2]
	if forward.x > spread.x + 0.02:
		return _sea_halves[3]
	return _sea_disc


static func _build_ocean() -> void:
	var rays := PackedVector3Array()
	for s in OCEAN_SEGMENTS:
		var angle := TAU * float(s) / float(OCEAN_SEGMENTS)
		rays.append(Vector3(cos(angle), 0.0, sin(angle)))
	var vertices := PackedVector3Array()
	vertices.resize(1 + OCEAN_RINGS * OCEAN_SEGMENTS)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var indices := PackedInt32Array()
	indices.resize(3 * OCEAN_SEGMENTS * (2 * OCEAN_RINGS - 1))
	var inner_radius := OCEAN_NEAR_M + OCEAN_STEP_M * (OCEAN_INNER_RINGS - 1)
	var growth := pow(OCEAN_FAR_M / inner_radius, 1.0 / float(OCEAN_RINGS - OCEAN_INNER_RINGS))
	for ring in OCEAN_RINGS:
		var r := OCEAN_NEAR_M + OCEAN_STEP_M * ring
		if ring >= OCEAN_INNER_RINGS:
			r = inner_radius * pow(growth, float(ring - OCEAN_INNER_RINGS + 1))
		for s in OCEAN_SEGMENTS:
			vertices[1 + ring * OCEAN_SEGMENTS + s] = rays[s] * r
	# Store each angular segment contiguously so a half-disc can take an
	# exact slice of the triangles without rotating or resampling the waves.
	var i := 0
	for s in OCEAN_SEGMENTS:
		var n := (s + 1) % OCEAN_SEGMENTS
		indices[i] = 0
		indices[i + 1] = 1 + n
		indices[i + 2] = 1 + s
		i += 3
		for ring in OCEAN_RINGS - 1:
			var inner := 1 + ring * OCEAN_SEGMENTS
			var outer := inner + OCEAN_SEGMENTS
			indices[i] = inner + s
			indices[i + 1] = outer + n
			indices[i + 2] = outer + s
			indices[i + 3] = inner + s
			indices[i + 4] = inner + n
			indices[i + 5] = outer + n
			i += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_sea_disc = _ocean_mesh(arrays)
	# Starting at +X and winding towards +Z gives halves facing +Z, -X,
	# -Z and +X. Append the first quarter to wrap the last half around.
	var quarter := indices.size() >> 2
	indices.append_array(indices.slice(0, quarter))
	for side in 4:
		arrays[Mesh.ARRAY_INDEX] = indices.slice(side * quarter, (side + 2) * quarter)
		_sea_halves.append(_ocean_mesh(arrays))


static func _ocean_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-OCEAN_FAR_M, -50.0, -OCEAN_FAR_M), Vector3(OCEAN_FAR_M * 2.0, 100.0, OCEAN_FAR_M * 2.0))
	return mesh


static func ring() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var segments := 56
	for s in segments:
		var a := TAU * float(s) / float(segments)
		vertices.append(Vector3(cos(a) * 0.93, 0.0, sin(a) * 0.93))
		vertices.append(Vector3(cos(a), 0.0, sin(a)))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	for s in segments:
		var i := s * 2
		var n := ((s + 1) % segments) * 2
		indices.append_array(PackedInt32Array([i, n, i + 1, i + 1, n, n + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A unit square platform, top face at y = 0 spanning -0.5..0.5, whose sides slope out and down to
## y = -1 like the batters of a cut-and-fill site. Scaled to a footprint and a depth where used.
## Keep a natural slope on longer sites. A fixed percentage around an airfield
## added hundreds of metres of empty ground at each end of the runway.
static func plinth(span_m: Vector2) -> ArrayMesh:
	var x := 0.5 + minf(0.12, 30.0 / maxf(span_m.x, 1.0))
	var z := 0.5 + minf(0.12, 30.0 / maxf(span_m.y, 1.0))
	var top := [Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5), Vector3(0.5, 0.0, 0.5), Vector3(-0.5, 0.0, 0.5)]
	var bottom := [Vector3(-x, -1.0, -z), Vector3(x, -1.0, -z), Vector3(x, -1.0, z), Vector3(-x, -1.0, z)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, top[0], top[1], top[2], top[3])
	for i in 4:
		var j := (i + 1) % 4
		_quad(st, bottom[i], bottom[j], top[j], top[i])
	st.generate_normals()
	return st.commit()


## Two triangles of a quad whose corners run clockwise as seen from the side it faces, which is
## Godot's front.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)
