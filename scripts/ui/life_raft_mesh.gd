extends RefCounted
## A four-metre octagonal inflatable in metres, waterline at zero. Two dark
## flotation tubes, a safety-orange canopy, two entry flaps and reflector tape.
## Vertex colours keep the little canopy legible in the observer pane at dawn.

static func build() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var fabric := StandardMaterial3D.new()
	fabric.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fabric.vertex_color_use_as_albedo = true
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, fabric)
	var radii := [1.9, 2.15, 2.0, 2.16, 1.97, 1.82, 1.66, 0.86, 0.0]
	var heights := [-0.23, 0.08, 0.24, 0.42, 0.65, 0.77, 1.28, 1.92, 2.07]
	var colors := ["141b23", "343a41", "131923", "373f43", "ff8b15", "f94c05", "ff7913", "ffd075"]
	for face in 8:
		var a := Vector3(cos(face * PI / 4.0), 0.0, sin(face * PI / 4.0))
		var b := a.rotated(Vector3.UP, -PI / 4.0)
		for band in colors.size():
			var low := Vector3.UP * float(heights[band])
			var high := Vector3.UP * float(heights[band + 1])
			var p := low + a * float(radii[band])
			var q := low + b * float(radii[band])
			var r := high + b * float(radii[band + 1])
			var s := high + a * float(radii[band + 1])
			var tint := Color(colors[band]).darkened(0.14 if face % 2 else 0.0)
			if band == 5 and face % 4 == 0:
				tint = Color("271b14")
			if band == 6 and face % 2 == 1:
				_quad(mesh, p, p.lerp(q, 0.40), s.lerp(r, 0.40), s, tint)
				_quad(mesh, p.lerp(q, 0.40), p.lerp(q, 0.60), s.lerp(r, 0.60), s.lerp(r, 0.40), Color.WHITE)
				p = p.lerp(q, 0.60)
				s = s.lerp(r, 0.60)
			_quad(mesh, p, q, r, s, tint)
	mesh.surface_end()
	return mesh


static func _quad(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	mesh.surface_set_color(tint)
	for point: Vector3 in [a, b, c, a, c, d]:
		mesh.surface_add_vertex(point)
