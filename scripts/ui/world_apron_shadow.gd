extends MultiMeshInstance3D
## Soft light loss directly under aircraft at the selected airfield. The
## whole apron and the rolling departure share one pool of feathered discs.

const Pose := preload("res://scripts/ui/aircraft_pose.gd")
const Field := preload("res://scripts/ui/world_airfield.gd")
const Art := preload("res://scripts/ui/world_light_points.gd")
# Enough for all 14 stands, a departure and a row of incoming aircraft.
# Each needs at most seven discs (cabin, wings and five wheel groups).
const LIMIT := 28 * 7

var _count := 0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/ui/world_apron_shadow.gdshader")
	var plane := PlaneMesh.new()
	plane.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = plane
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0


## Read each moving leg once in its extended pose. Use its rubber mesh so
## the contact stays under the tyre on swept legs and multi-axle trucks.
## Store the local X and Z of the centre, then the two radii.
static func measure(root: Node3D, pitch: float) -> Array[Vector4]:
	if root.has_meta("tyre_marks"):
		return root.get_meta("tyre_marks")
	var out: Array[Vector4] = []
	var rest := Transform3D(Basis(Vector3.BACK, pitch), Vector3.ZERO)
	for leg: Node3D in root.get_meta("gear", []):
		var wheel := leg.find_child("rubber*", true, false) as MeshInstance3D
		if wheel == null:
			continue
		var tyre := rest * Pose.relative_transform(wheel, root) * wheel.get_aabb()
		var centre := tyre.get_center()
		var rim := maxf(tyre.size.y, 0.12)
		out.append(Vector4(centre.x, centre.z, tyre.size.x * 0.66 + rim * 0.62, tyre.size.z * 0.71 + rim * 0.64))
	root.set_meta("tyre_marks", out)
	return out


## Keep the ground marks horizontal when the airframe rotates on takeoff.
static func on_pavement(pose: Transform3D, height: float, metre: float) -> Transform3D:
	var at := pose.origin
	# The paint on a stand is slightly raised above the paving.
	at.y = (height - Field.APRON + 0.13) * metre
	var yaw := pose.basis.orthonormalized().get_euler().y
	return Transform3D(Basis(Vector3.UP, yaw).scaled(pose.basis.get_scale()), at)


func refresh(parked: Dictionary, metre: float, deck: Transform3D, arrivals: Dictionary, records: Dictionary) -> void:
	_count = 0
	for a: Unit in parked:
		var model: Dictionary = parked[a]
		var plane: Node3D = model.node
		var height := Field.APRON
		if model.moving:
			height = Field.TAXI if a.spec.can_hover else Field.STRIP
		_imprint(a, plane.transform, height, metre, model.bottom, model.tyres)
	if not arrivals.is_empty():
		_incoming(deck.affine_inverse(), metre, arrivals, records)
	multimesh.visible_instance_count = _count
	visible = _count > 0


func _incoming(to_deck: Transform3D, metre: float, arrivals: Dictionary, records: Dictionary) -> void:
	for a: Unit in arrivals:
		var rec: Dictionary = records.get("u:%d" % a.id, {})
		if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != a or not rec.has("pose") or rec.pose.gear < 1.0:
			continue
		var plane: Node3D = rec.root
		var pose := to_deck * plane.transform
		var at := pose.origin / metre
		var line := Field.TAXI_Z if a.spec.can_hover else Field.STRIP_Z
		if not plane.visible or absf(at.x) > 1200.0 or absf(at.z - line) > 24.0 or at.y > 40.0:
			continue
		var rest: Vector2 = Art.TAILWHEELS.get(a.spec.id, Vector2.ZERO)
		var bottom := rest.y if rest != Vector2.ZERO else Pose.standing_bottom(plane)
		_imprint(a, pose, Field.TAXI if a.spec.can_hover else Field.STRIP, metre, bottom, measure(plane, rest.x))


func _imprint(a: Unit, pose: Transform3D, height: float, metre: float, bottom: float, tyres: Array) -> void:
	var scale_m := pose.basis.x.length() / metre
	var lift := pose.origin.y / metre + bottom * scale_m - (height - Field.APRON)
	var fade := 1.0 - smoothstep(0.1, 9.0, lift)
	if fade <= 0.0:
		return
	var frame := on_pavement(pose, height, metre)
	var length := a.spec.length_m / scale_m
	_disc(frame, length * 0.60, length * 0.235, 0.38 * fade)
	if not a.spec.can_hover:
		_disc(frame, length * 0.23, length * 0.61, 0.17 * fade)
	for tyre: Vector4 in tyres:
		var contact := frame.translated_local(Vector3(tyre.x, 0.0, tyre.y))
		_disc(contact, tyre.z, tyre.w, 0.69 * fade * fade)


func _disc(frame: Transform3D, length: float, width: float, strength: float) -> void:
	if _count >= LIMIT:
		return
	multimesh.set_instance_transform(_count, frame.scaled_local(Vector3(length, 1.0, width)))
	multimesh.set_instance_color(_count, Color(1, 1, 1, strength))
	_count += 1
