class_name WorldModels
extends RefCounted
## The world view's model pool: GLB instances by id, generic contact markers and the sonobuoy
## float, with each model's bounds measured once. A node comes out of the pool shown and goes
## back hidden with its transform reset, so a busy picture does not churn the scene tree. A GLB is
## dressed in the world view's finishes (WorldMaterials) once, when it is first instanced.

static var _scene_cache: Dictionary = {}
static var _bounds_cache: Dictionary = {}
var _pool: Dictionary = {}  # model id -> Array[Node3D]


## An instance of a model under `parent`, from the pool when one is free. Returns {node, bounds, meshes}.
func acquire(model_id: String, parent: Node3D) -> Dictionary:
	var free: Array = _pool.get(model_id, [])
	var node: Node3D
	if not free.is_empty():
		node = free.pop_back()
		_pool[model_id] = free
	else:
		node = _instantiate(model_id)
		parent.add_child(node)
	node.visible = true
	# Cache the authored mesh list before operational fittings/rotor discs/lights are attached.
	# Reusing a pooled aircraft must not tint its stores or enlarge its rotor/bounds estimate.
	if not node.has_meta("model_meshes"):
		node.set_meta("model_meshes", node.find_children("*", "MeshInstance3D", true, false))
	var meshes: Array = node.get_meta("model_meshes")
	if not _bounds_cache.has(model_id):
		var bounds := AABB()
		var first := true
		var inverse := node.global_transform.affine_inverse()
		for mi: MeshInstance3D in meshes:
			var b := (inverse * mi.global_transform) * mi.get_aabb()
			bounds = b if first else bounds.merge(b)
			first = false
		if first:
			bounds = AABB(Vector3(-5, -1, -1), Vector3(10, 2, 2))
		_bounds_cache[model_id] = bounds
	return {"node": node, "bounds": _bounds_cache[model_id], "meshes": meshes}


func _instantiate(model_id: String) -> Node3D:
	if model_id.begins_with("marker:"):
		return _marker(model_id.get_slice(":", 1))
	if not _scene_cache.has(model_id):
		var path := "res://assets/models/%s.glb" % model_id
		_scene_cache[model_id] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scene_cache[model_id]
	if scene == null:
		return _marker("surface")
	var node := scene.instantiate() as Node3D
	if node == null:
		return _marker("surface")
	WorldMaterials.dress(node, model_id)
	return node


## Generic contact shapes, a shell's tracer and the sonobuoy float, all normalised to 10 units along +X like the
## GLBs, so one scale rule serves everything.
static func _marker(kind: String) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"air":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 1.1
			cone.height = 10.0
			cone.radial_segments = 16
			mi.mesh = cone
			mi.rotation.z = deg_to_rad(-90.0)
		"weapon":
			var dart := CylinderMesh.new()
			dart.top_radius = 0.0
			dart.bottom_radius = 0.5
			dart.height = 10.0
			dart.radial_segments = 10
			mi.mesh = dart
			mi.rotation.z = deg_to_rad(-90.0)
		"tracer":
			var streak := CylinderMesh.new()
			streak.top_radius = 0.35
			streak.bottom_radius = 0.08
			streak.height = 10.0
			streak.radial_segments = 6
			streak.rings = 1
			mi.mesh = streak
			mi.rotation.z = deg_to_rad(-90.0)
		"buoy":
			var can := CylinderMesh.new()
			can.top_radius = 1.6
			can.bottom_radius = 1.6
			can.height = 5.0
			can.radial_segments = 12
			mi.mesh = can
			mi.position.y = -1.5
			var paint := StandardMaterial3D.new()
			paint.albedo_color = Color(0.95, 0.5, 0.12)
			paint.emission_enabled = true
			paint.emission = Color(0.95, 0.5, 0.12)
			paint.emission_energy_multiplier = 0.4
			mi.material_override = paint
			var mast := MeshInstance3D.new()
			var pole := CylinderMesh.new()
			pole.top_radius = 0.12
			pole.bottom_radius = 0.12
			pole.height = 5.0
			pole.radial_segments = 6
			mast.mesh = pole
			mast.position.y = 2.5
			mast.material_override = paint
			mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mast)
		_:
			var hull := CapsuleMesh.new()
			hull.radius = 0.7 if kind == "subsurface" else 0.55
			hull.height = 10.0
			hull.radial_segments = 14
			mi.mesh = hull
			mi.rotation.z = deg_to_rad(90.0)
	root.add_child(mi)
	return root


## These models use the art builder's open titanium tailpipes. Find the centres
## of the exit rims once, relative to the model or its moving exhaust pivot.
## Other craft (including turboprops) get no speculative point of light.
const SINGLE_PIPE := ["usn_fighter_f35c", "usmc_fighter_f35b", "rn_fighter_f35b", "jasdf_fighter_f35b",
	"swe_fighter_gripen_c", "usaf_fighter_f16c", "usaf_fighter_f35a", "jasdf_fighter_f2"]
const TWIN_PIPE := ["usn_fighter_fa18e", "usn_fighter_fa18f", "usn_ea_ea18g",
	"cw90_f14a", "rfn_fighter_su35s", "rfn_strike_su30sm", "pla_fighter_j15", "pla_fighter_j16",
	"fra_fighter_rafale_m", "raf_fighter_typhoon", "usaf_fighter_f15ex"]
static var _outlet_cache: Dictionary = {}


static func jet_outlets(model_id: String, meshes: Array) -> PackedVector3Array:
	if _outlet_cache.has(model_id):
		return _outlet_cache[model_id]
	var outlets := PackedVector3Array()
	var twin := model_id in TWIN_PIPE
	if not twin and model_id not in SINGLE_PIPE:
		return outlets
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or (mi.name != &"titanium" and not mi.name.begins_with("titanium_JetVectorPivotExhaust")):
			continue
		var x := mi.get_aabb().position.x
		var rim := AABB()
		var first := true
		var vertices: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if v.x > x + 0.001 or (twin and v.z < 0.0):
				continue
			rim = AABB(v, Vector3.ZERO) if first else rim.expand(v)
			first = false
		if not first:
			var centre := mi.transform * rim.get_center()
			outlets.append(centre)
			if twin:
				outlets.append(Vector3(centre.x, centre.y, -centre.z))
		break
	_outlet_cache[model_id] = outlets
	return outlets


## Where a helicopter's main rotor turns, in model units: Vector4(hub x, blade height, hub z,
## radius). The blades are thin and span wider than anything else high on the airframe, so the
## blade plane is the height band, in the upper half, whose vertices cover the widest area; the
## hub is the middle of that band and the radius half its span. Measured once per model.
static var _rotor_cache: Dictionary = {}

static func rotor_plane(model_id: String, meshes: Array, bounds: AABB) -> Vector4:
	if _rotor_cache.has(model_id):
		return _rotor_cache[model_id]
	# A pivoted rotor is already authored about its hub. Its vertices are in
	# the hinge frame and cannot be binned with the cabin's coordinates.
	for mi: MeshInstance3D in meshes:
		var parent := mi.get_parent() as Node3D
		if parent != null and parent.name.begins_with("MainRotorPivot"):
			var hub := parent.position
			var radius := 0.0
			for blade: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
				var verts: PackedVector3Array = blade.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for v in verts:
					radius = maxf(radius, Vector2(v.x, v.z).length())
			var disc := Vector4(hub.x, hub.y, hub.z, radius)
			_rotor_cache[model_id] = disc
			return disc
	const BINS := 48
	var lo := bounds.position.y
	var span := maxf(bounds.size.y, 1e-3)
	var boxes: Array = []
	boxes.resize(BINS)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var bin := clampi(int((v.y - lo) / span * BINS), 0, BINS - 1)
				var r: Rect2 = boxes[bin] if boxes[bin] != null else Rect2(v.x, v.z, 0.0, 0.0)
				boxes[bin] = r.expand(Vector2(v.x, v.z))
	var best := -1
	var best_area := 0.0
	for bin in range(BINS / 2, BINS):
		if boxes[bin] == null:
			continue
		var area: float = (boxes[bin] as Rect2).get_area()
		if area > best_area:
			best_area = area
			best = bin
	var plane := Vector4(bounds.get_center().x, bounds.end.y, bounds.get_center().z, bounds.size.x * 0.41)
	if best >= 0:
		var r: Rect2 = boxes[best]
		plane = Vector4(r.get_center().x, lo + (float(best) + 0.5) / BINS * span, r.get_center().y, maxf(r.size.x, r.size.y) * 0.5)
	_rotor_cache[model_id] = plane
	return plane


## Returns a node to the pool.
func release(model_id: String, node: Node3D) -> void:
	node.visible = false
	node.transform = Transform3D.IDENTITY
	var fittings := node.get_node_or_null("OperationalFittings") as Node3D
	if fittings != null: fittings.visible = false
	var free: Array = _pool.get(model_id, [])
	free.append(node)
	_pool[model_id] = free
