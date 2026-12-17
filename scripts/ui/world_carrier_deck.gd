extends Node3D
## One set of parked models, shared by each friendly ship or airfield the observer
## can follow. The observer never asks a contact what it has in its hangar.
## Nothing here changes the roster or the timing of a departure.

const Motion := preload("res://scripts/ui/world_carrier_motion.gd")
const Art := preload("res://scripts/ui/world_light_points.gd")
const ApronShadow := preload("res://scripts/ui/world_apron_shadow.gd")
const Field := preload("res://scripts/ui/world_airfield.gd")
const Rescue := preload("res://scripts/ui/world_rescue.gd")
const Pose := preload("res://scripts/ui/aircraft_pose.gd")
# Along the centreline, to starboard (metres), then yaw of a display model.
const CARRIER := [
	Vector3(107, 13, 116), Vector3(84, 14, 116), Vector3(-105, 17.2, 75),
	Vector3(50, 14, 108), Vector3(-14, -29, -85), Vector3(-130, 17.2, 71),
	Vector3(25, 16, 105), Vector3(98, -10, -111),
]
const HELIPAD := [Vector3.ZERO]
const SHORT := [Vector3(81, -7.65, 0), Vector3(-81, -7.65, 0), Vector3(-54, -7.65, 0), Vector3(-108, -7.65, 0)]
# Keep the centre of each deck open, including the short roll of fixed-wing
# aircraft. Reserve the ramp on Queen Elizabeth and the island on Mistral.
const PARKING := {
	"usn_lhd_wasp": SHORT,
	"usn_lha_america": [
		Vector3(92, 9.2, 125), Vector3(-95, 9, 83), Vector3(-73, 9, 83),
		Vector3(70, 9.5, 125), Vector3(-105, -9, -100), Vector3(92, -8.8, -117),
	],
	"fra_lhd_mistral": [
		Vector3(-73, 7.1, 90), Vector3(-48, 7.1, 88),
		Vector3(49, -6.3, -90), Vector3(-23, 7.1, 88),
	],
	"fra_cvn_charles_de_gaulle": [
		Vector3(92, 8, 126), Vector3(0, 14, 86), Vector3(-102, 14.5, 73),
		Vector3(-79, 14.5, 72), Vector3(73, 11, 125), Vector3(-4, -25, -80),
	],
	"rn_cvf_queen_elizabeth": [
		Vector3(88, 12, 124), Vector3(-110, 12, 80), Vector3(-91, -17.5, -90),
		Vector3(-78, 13, 90), Vector3(64, 14, 123), Vector3(13, -25, -86),
		Vector3(-13, -25, -90), Vector3(78, -16, -105),
	],
}
const ROLL_TIME_S := 5.0

var ship: Unit
var roster: Array[Unit] = []
var spots: Dictionary = {}   # unit -> slot, also held while that aircraft is away
var parked: Dictionary = {}  # unit -> node and measured bounds
var next_off: Unit
var _models := WorldModels.new()
var _deck := Vector4.ZERO
var _spares: Array[MeshInstance3D] = []
var _static: Dictionary = {}  # model id -> parked mesh, scale and wheel height
var _layout: Array = []
var _edge: MultiMeshInstance3D
var _floods: Field.Floodlights
var _shade: ApronShadow
var _changed := false


func clear() -> void:
	visible = false
	if _shade != null:
		_shade.clear()
	if _floods != null:
		_floods.visible = false
	for aircraft: Unit in parked.keys():
		_store(aircraft)
	spots.clear()
	roster.clear()
	ship = null
	next_off = null


func update(records: Dictionary, focus: String, phase: float, lead: float, lamps: bool, occupied: Dictionary, power := 0.0) -> void:
	var rec: Dictionary = records.get(focus, {})
	var entry: Dictionary = rec.get("entry", {})
	var owner: Unit = entry.get("unit") if entry.get("kind") == "own" else null
	if owner != null and owner.in_flight():
		var base := Rescue.destination(owner)
		if base == null:
			base = Pose.nearby_base(owner)
		owner = base if base != null and base.position.distance_squared_to(owner.position) <= 4.0 else null
		if owner != null:
			rec = records.get("u:%d" % owner.id, {})
			entry = rec.get("entry", {})
			if entry.get("kind") != "own" or entry.get("unit") != owner:
				owner = null
	var id: String = rec.get("model_id", "")
	var rotary := Art.HELIPADS.has(id)
	var shore := Field.supports(id)
	if owner == null or not owner.alive or owner.departed or not (rotary or shore or Art.FLIGHT_DECKS.has(id)) or rec.get("root") == null:
		if ship != null:
			clear()
		return
	var hull := rec.root as Node3D
	if owner != ship or roster != owner.embarked:
		clear()
		ship = owner
		if shore:
			_deck = Field.deck(rec.bounds)
			_layout = Field.stands(id)
		else:
			_deck = Art.HELIPADS[id] if rotary else Art.FLIGHT_DECKS[id]
			_layout = Art.LANDING_OFFSETS.get(id, HELIPAD) if rotary else PARKING.get(id, CARRIER)
		_assign_spots()
		if _edge != null:
			_edge.multimesh = null
	if lamps and not shore and (_edge == null or _edge.multimesh == null):
		_light_deck(id)
	if _edge != null:
		_edge.visible = lamps and not shore
	# Keep aircraft feet on the deck through roll, heave and a floating-origin change.
	transform = hull.transform.translated_local(Vector3(_deck.x, _deck.y, _deck.z))
	visible = hull.visible
	if shore and lamps and power > 0.0:
		if _floods == null:
			_floods = Field.Floodlights.new()
			add_child(_floods)
		_floods.show_apron(id, _deck.w, power)
	elif _floods != null:
		_floods.visible = false
	var first: Unit
	for a: Unit in roster:
		if _aboard(a) and a.flight_state == Unit.FlightState.LAUNCHING:
			if first == null or a.state_timer_s < first.state_timer_s:
				first = a
	if first != next_off and next_off != null:
		_store(next_off)
	next_off = first
	if first != null and AviationManager.launch_suspension(ship) != "":
		lead = 0.0
	if rotary:
		_update_circles(occupied[ship] if occupied.has(ship) else _assign_circles(ship, []), phase)
		_ground_shadows(id, false, first != null, occupied, records)
		return
	for a: Unit in spots:
		if not _aboard(a):
			_store(a)
		elif a != first and not parked.has(a):
			_place(a, _layout[spots[a]], 0.0, false)
	if first != null and shore:
		_roll_from_field(first, phase, lead)
	elif first != null:
		# The simulation hands the aircraft to the airborne view above
		# its ship's centre. Finish the short deck animation at that point.
		var fraction := clampf(1.0 - (first.state_timer_s - lead) / ROLL_TIME_S, 0.0, 1.0)
		var distance := 0.0 if first.spec.can_hover else -64.0 * (1.0 - fraction * fraction)
		var pad := Pose.pad_z(id, first.spec.can_hover)
		_place(first, Vector3(distance, pad, 0.0), phase, true)
		if not first.spec.can_hover and parked.has(first):
			var roll := parked[first].node as Node3D
			var rotation_fraction := smoothstep(0.69, 1.0, fraction)
			roll.rotate_object_local(Vector3.BACK, Motion.ROTATE_RAD * rotation_fraction)
			roll.position.y += Motion.ROTATE_M * rotation_fraction * _deck.w
	_ground_shadows(id, shore, first != null, occupied, records)


func _ground_shadows(id: String, shore: bool, moving: bool, occupied: Dictionary, records: Dictionary) -> void:
	var arrivals: Dictionary = occupied.get(ship, {})
	var dirty := _changed or moving or not arrivals.is_empty()
	if dirty and _shade == null:
		_shade = ApronShadow.new()
		add_child(_shade)
	if not shore and _shade != null and (dirty or _shade.visible):
		_shade.follow(id, global_transform, _deck.w)
	if dirty:
		_shade.refresh(parked, _deck.w, transform, arrivals, records)
	# Clear the last imprint when an arrival leaves the surface.
	_changed = not arrivals.is_empty()


## Match the airborne handoff over the strip. On a short countdown a
## model joins a roll already in progress. Rotation starts before liftoff.
func _roll_from_field(aircraft: Unit, phase: float, lead: float) -> void:
	if aircraft.spec.can_hover:
		_place(aircraft, Vector3(0.0, Field.TAXI_Z, 0.0), phase, true)
		if parked.has(aircraft):
			parked[aircraft].node.position.y += (Field.TAXI - Field.APRON) * _deck.w
		return
	var t := clampf(1.0 - (aircraft.state_timer_s - lead) / Field.ROLL_S, 0.0, 1.0)
	var run := -Field.ROLL_M * (1.0 - t * t)
	_place(aircraft, Vector3(run, Field.STRIP_Z, 0.0), phase, true)
	if parked.has(aircraft):
		var roll := parked[aircraft].node as Node3D
		var rotate := smoothstep(0.66, 0.90, t)
		var lift := smoothstep(0.74, 1.0, t) * AviationManager.DEPARTURE_ALTITUDE_M
		var offset := maxf(0.0, aircraft.spec.length_m * 0.025 * rotate - lift)
		roll.rotate_object_local(Vector3.BACK, 0.09 * rotate)
		roll.position.y += (Field.STRIP - Field.APRON + lift + offset) * _deck.w


## A launch starts where the aircraft was parked when possible. A visiting
## flight or one from below deck takes a free circle. This does not allocate
## simulation slots or give the observer access to any other ship's roster.
static func _vacant(mask: int, preferred: int, count: int) -> int:
	if preferred >= 0 and preferred < count and not (mask & (1 << preferred)):
		return preferred
	for i in count:
		if not (mask & (1 << i)):
			return i
	return -1


func circles(airborne: Array[Dictionary], records: Dictionary) -> Dictionary:
	var arrivals := {}
	var result := {}
	for entry in airborne:
		var a: Unit = entry.get("unit")
		if a == null or not a.alive or not a.in_flight() or entry.get("kind") != "own":
			continue
		var base := Rescue.destination(a)
		if base == null:
			if entry.height_m >= Pose.DECK_CEILING_M:
				continue
			base = Pose.nearby_base(a)
		if base == null or base.faction != a.faction or a.position.distance_to(base.position) > Pose.DECK_RANGE_NM:
			continue
		var rec: Dictionary = records.get("u:%d" % base.id, {})
		if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != base:
			continue
		if Art.FLIGHT_DECKS.has(rec.model_id):
			# Full decks have a clear centre lane. Keep their returns in
			# the visible list without claiming a helicopter circle.
			if a.flight_state == Unit.FlightState.RECOVERING:
				if not result.has(base):
					result[base] = {}
				result[base][a] = 0
			continue
		if not a.spec.can_hover or not Art.HELIPADS.has(rec.model_id):
			continue
		if not arrivals.has(base):
			arrivals[base] = []
		arrivals[base].append(a)
	for base: Unit in arrivals:
		result[base] = _assign_circles(base, arrivals[base])
	Field.arrivals(airborne, records, result)
	return result


## Allocate in roster order, then visitor id order. A focus change or a
## different order from the chart must not shuffle aircraft between pads.
static func _assign_circles(base: Unit, arriving: Array) -> Dictionary:
	var count: int = Art.LANDING_OFFSETS.get(base.spec.id, HELIPAD).size()
	var allocations := {}
	var mask := 0
	for i in base.embarked.size():
		var a := base.embarked[i]
		if not a.alive or a.departed or a.home != base or a.faction != base.faction or not a.spec.can_hover:
			continue
		if a.flight_state != Unit.FlightState.LAUNCHING and a not in arriving:
			continue
		var slot := _vacant(mask, i, count)
		if slot < 0:
			break
		allocations[a] = slot
		mask |= 1 << slot
	if arriving.size() > 1:
		arriving.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
	for a: Unit in arriving:
		if allocations.has(a):
			continue
		var slot := _vacant(mask, -1, count)
		if slot < 0:
			break
		allocations[a] = slot
		mask |= 1 << slot
	return allocations


func _update_circles(allocations: Dictionary, phase: float) -> void:
	var busy := allocations.values()
	for a: Unit in parked.keys():
		if allocations.has(a) and _aboard(a):
			continue
		if parked[a].moving or not spots.has(a) or not _aboard(a) or spots[a] in busy:
			_store(a)
	for a: Unit in spots:
		if _aboard(a) and not parked.has(a) and a.flight_state != Unit.FlightState.LAUNCHING and spots[a] not in busy:
			_place(a, _layout[spots[a]], 0.0, false)
	for a: Unit in allocations:
		if _aboard(a):
			_place(a, _layout[allocations[a]], phase, true)


## Reuse the navigation light shader. One batch for the low edge lights.
func _light_deck(id: String) -> void:
	if _edge == null:
		_edge = MultiMeshInstance3D.new()
		_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/ui/world_light.gdshader")
		material.set_shader_parameter("color", Color(0.55, 0.78, 0.96))
		material.render_priority = 2
		_edge.material_override = material
		add_child(_edge)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.012
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	var points := PackedVector3Array()
	if Art.DECK_LAMPS.has(id):
		points = PackedVector3Array(Art.DECK_LAMPS[id])
	elif id == "usn_lhd_wasp":
		for x in range(-120, 121, 12):
			points.append(Vector3(x, 0.26, -16.8 if x < 74 else -12.2))
			if x < -41 or x > 55:
				points.append(Vector3(x, 0.26, 16.0 if x < 74 else 11.7))
	else:
		for x in range(-156, 39, 10):
			var centre := -0.158 * (x + 156.0)
			for side in [-1, 1]:
				points.append(Vector3(x, 0.26, centre + side * 11.68))
		for x in range(48, 160, 11):
			for side in [-1, 1]:
				points.append(Vector3(x, 0.26, side * (12.8 if x > 125 else 19.7)))
	batch.instance_count = points.size()
	for i in points.size():
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i] * _deck.w))
	_edge.multimesh = batch


func _aboard(a: Unit) -> bool:
	return a.alive and not a.departed and a.home == ship and a.faction == ship.faction and a.flight_state in [
		Unit.FlightState.STOWED, Unit.FlightState.LAUNCHING, Unit.FlightState.TURNAROUND] and (_layout.size() > 1 or a.spec.can_hover)


## Include a representative of each type before assigning a second one.
## A departure leaves its original spot empty. Airframes below deck are
## still available in F3, even when the visible spots are full.
func _assign_spots() -> void:
	roster.assign(ship.embarked)
	if Art.LANDING_OFFSETS.has(ship.spec.id):
		# Match the index used for a departure and its return.
		for i in mini(roster.size(), _layout.size()):
			if roster[i].spec.can_hover:
				spots[roster[i]] = i
		return
	var types := {}
	var spare: Array[Unit] = []
	for a in roster:
		if spots.size() == _layout.size():
			break
		if not a.alive or a.home != ship or a.faction != ship.faction or a.departed:
			continue
		if _layout.size() == 1 and not a.spec.can_hover:
			continue
		if not types.has(a.spec.id):
			types[a.spec.id] = true
			spots[a] = spots.size()
		else:
			spare.append(a)
	for a in spare:
		if spots.size() == _layout.size():
			break
		spots[a] = spots.size()


func _store(a: Unit) -> void:
	if not parked.has(a):
		return
	if parked[a].moving:
		_models.release(a.spec.id, parked[a].node)
	else:
		var still := parked[a].node as MeshInstance3D
		still.visible = false
		still.mesh = null
		_spares.append(still)
	parked.erase(a)
	_changed = true


func _place(a: Unit, spot: Vector3, phase: float, moving: bool) -> void:
	if parked.has(a) and parked[a].moving != moving:
		_store(a)
	if not parked.has(a):
		if not ResourceLoader.exists("res://assets/models/%s.glb" % a.spec.id):
			return
		parked[a] = _airframe(a, moving)
		_changed = true
	var model: Dictionary = parked[a]
	var plane := model.node as Node3D
	if moving:
		Pose.animate(plane, phase, 1.0, true, 1.0 if a.spec.can_hover else 0.0)
	# The hull includes overhangs. Only the marked parking position
	# follows its scale. A plane keeps its own span through lift-off.
	var local_scale: float = model.scale / scale.x
	plane.basis = Basis(Vector3.UP, deg_to_rad(spot.z)).scaled(Vector3.ONE * local_scale)
	if moving and model.pitch != 0.0:
		plane.rotate_object_local(Vector3.BACK, model.pitch)
	plane.position = Vector3(spot.x, Motion.CLEAR_M, spot.y) * _deck.w
	plane.position.y -= model.bottom * local_scale


func _airframe(a: Unit, moving: bool) -> Dictionary:
	var id := a.spec.id
	if moving or not _static.has(id):
		var model := _models.acquire(id, self)
		var node: Node3D = model.node
		if not node.has_meta("propellers"):
			Pose.prepare(node)
		Pose.animate(node, 0.0, 1.0, true, 1.0 if a.spec.can_hover else 0.0)
		var rest: Vector2 = Art.TAILWHEELS.get(id, Vector2.ZERO)
		var bottom := rest.y if rest != Vector2.ZERO else Pose.standing_bottom(node)
		var scale_m := WorldPresentation.model_scale(a.spec.length_m, model.bounds.size.x)
		var tyres := ApronShadow.measure(node, rest.x)
		if moving:
			return {"node": node, "bottom": bottom, "scale": scale_m, "moving": true, "pitch": rest.x, "tyres": tyres}
		_static[id] = {"mesh": _combine(node, rest.x), "bottom": bottom, "scale": scale_m, "tyres": tyres}
		_models.release(id, node)
	var static_model: Dictionary = _static[id]
	var still: MeshInstance3D
	if _spares.is_empty():
		still = MeshInstance3D.new()
		add_child(still)
	else:
		still = _spares.pop_back()
		still.visible = true
	still.mesh = static_model.mesh
	return {"node": still, "bottom": static_model.bottom, "scale": static_model.scale, "moving": false, "tyres": static_model.tyres}


## A parked aircraft needs a silhouette, paint and shadows. Freeze each type
## in its deck pose once. One draw per spot, without a separate copy of every
## window, wheel and blade. Only the moving aircraft has animated parts.
static func _combine(root: Node3D, pitch: float) -> ArrayMesh:
	var pose := Transform3D(Basis(Vector3.BACK, pitch), Vector3.ZERO)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colours := PackedColorArray()
	for part: MeshInstance3D in root.get_meta("model_meshes"):
		var local := pose * Pose.relative_transform(part, root)
		for i in part.mesh.get_surface_count():
			tool.append_from(part.mesh, i, local)
			var paint := part.get_active_material(i)
			var colour := Color.WHITE
			if paint is ShaderMaterial:
				colour = paint.get_shader_parameter("albedo")
			elif paint is BaseMaterial3D:
				colour = paint.albedo_color
			var section := PackedColorArray()
			section.resize(part.mesh.surface_get_array_len(i))
			section.fill(colour)
			colours.append_array(section)
	var arrays := tool.commit_to_arrays()
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.64
	mesh.surface_set_material(0, finish)
	return mesh
