extends RefCounted
## A displayed aircraft's attitude. The model can go back to the pool, but these
## samples belong to this observation only. Angles are radians in the +X nose frame.

# Start clearing a landing circle before a descending aircraft is
# directly over it. The same band releases a departing helicopter.
const DECK_BLEND_M := 60.0
const DECK_CEILING_M := AviationManager.FINAL_APPROACH_ALTITUDE_M + DECK_BLEND_M
const DECK_RANGE_NM := 0.2

var bank := 0.0
var pitch := 0.0
var climb := 0.0
var gear := 0.0
var nacelle := 0.0
var _heading := 0.0
var _height := 0.0
var _sample_time := -INF
var _frame_time := 0.0
var _target := Vector2.ZERO


func sample(unit: Unit, heading: float, height: float, now: float, lead: float, paused: bool, own: bool) -> void:
	var dt := now - _sample_time
	var recovering := unit.flight_state == Unit.FlightState.RECOVERING
	var vertical := 1.0 if recovering else 1.0 - smoothstep(20.0, 120.0, unit.speed_kn)
	if dt < 0.0 or dt > 15.0:
		# First sighting, a seek, or a fresh sortie. Do not invent a turn across the gap.
		_heading = heading
		_height = height
		_sample_time = now
		_frame_time = now + lead
		bank = 0.0
		pitch = 0.0
		climb = 0.0
		_target = Vector2.ZERO
		var departing := own and unit.home != null and height <= AviationManager.DEPARTURE_ALTITUDE_M + 5.0 and unit.position.distance_to(unit.home.position) < 0.2
		gear = 1.0 if recovering or departing else 0.0
		nacelle = maxf(gear, vertical)
		return
	# A single step while paused still advances simulation time. Only
	# freeze when looking again at the exact same instant.
	if paused and dt == 0.0:
		return
	if dt > 0.0:
		var speed := unit.speed_kn * 0.514444
		var turn := deg_to_rad(Geo.heading_delta(_heading, heading)) / dt
		climb = (height - _height) / dt
		# +Z is starboard, so a right turn rolls that wing down about +X.
		var limit := deg_to_rad(22.0 if unit.spec.can_hover else 52.0)
		_target.x = clampf(atan(speed * turn / 9.81), -limit, limit)
		# A helicopter can climb vertically without tipping its nose up.
		_target.y = -0.09 * smoothstep(0.0, 50.0, speed) if unit.spec.can_hover else clampf(atan2(climb, maxf(speed, 1.0)), -0.28, 0.38)
		_heading = heading
		_height = height
		_sample_time = now
	var elapsed := maxf(now + lead - _frame_time, 0.0)
	_frame_time += elapsed
	bank = lerpf(bank, _target.x, 1.0 - exp(-2.0 * elapsed))
	pitch = lerpf(pitch, _target.y, 1.0 - exp(-2.8 * elapsed))
	gear = move_toward(gear, 1.0 if recovering else 0.0, elapsed / 3.0)
	nacelle = move_toward(nacelle, vertical, elapsed / 4.0)


## Discover authored moving parts once, before any extra fittings are attached.
static func prepare(root: Node3D) -> void:
	for pair in [["propellers", "PropellerPivot"], ["rotors", "MainRotorPivot"], ["tail_rotors", "TailRotorPivot"], ["gear", "LandingGearPivot"],
			["tilt_pods", "TiltPodPivot"], ["tilt_rotors", "TiltRotorPivot"], ["domes", "RotodomePivot"],
			["vector_ports", "JetVectorPivot"]]:
		root.set_meta(pair[0], root.find_children(pair[1] + "*", "Node3D", true, false))
	for pivot: Node3D in root.get_meta("vector_ports"):
		if pivot.name.begins_with("JetVectorPivotExhaust"):
			root.set_meta("exhaust_pivot", pivot)
			root.set_meta("lift_door", root.find_child("LiftDoorPivot*", true, false))
			root.set_meta("lift_fan", root.find_child("LiftFanPivot*", true, false))


## The Osprey, Sea Knight and Kamovs each have two three-blade rotors.
## Put the blur on each pivot, so it tilts or counter-rotates with that hub.
static func add_sweeps(root: Node3D, plane: PlaneMesh, material: ShaderMaterial) -> void:
	var pods: Array = root.get_meta("tilt_rotors", [])
	var vertical := pods.is_empty()
	var hubs: Array = root.get_meta("rotors", []) if vertical else pods
	for rotor: Node3D in hubs:
		var blades := rotor.find_child("rubber*", true, false) as MeshInstance3D
		if blades == null:
			continue
		var radius := 0.0
		for point: Vector3 in blades.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			radius = maxf(radius, Vector2(point.x if vertical else point.y, point.z).length())
		var disc := MeshInstance3D.new()
		disc.name = "Sweep"
		disc.mesh = plane
		disc.material_override = material
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vertical:
			disc.position.y = blades.get_aabb().get_center().y
		else:
			disc.position.x = blades.get_aabb().get_center().x
			disc.rotation.z = -PI * 0.5
		disc.scale = Vector3.ONE * radius
		rotor.add_child(disc)
		rotor.set_meta("sweep", disc)


## Keep the view's motion and the silhouette bake on the same axis.
static func tail_axis(pivot: Node3D) -> Vector3:
	if pivot.name.begins_with("TailRotorPivotFlat"):
		return Vector3.BACK
	return Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-16.0))


static func animate(root: Node3D, phase: float, extension: float, flying: bool, nacelle := 0.0, dome_phase := 0.0) -> void:
	var angle := phase if flying else 0.0
	for pivot: Node3D in root.get_meta("domes", []):
		pivot.rotation.y = dome_phase if flying else 0.0
	for pivot: Node3D in root.get_meta("propellers", []):
		pivot.rotation.x = angle
	for pivot: Node3D in root.get_meta("rotors", []):
		pivot.rotation.y = -angle if pivot.name.begins_with("MainRotorPivotCounter") else angle
		if pivot.has_meta("sweep"):
			(pivot.get_meta("sweep") as MeshInstance3D).visible = flying
	for pivot: Node3D in root.get_meta("tail_rotors", []):
		pivot.basis = Basis(tail_axis(pivot), angle * 2.0)
	var pairs: Array = root.get_meta("tilt_rotors", [])
	if not pairs.is_empty():
		var tilt := Basis(Vector3.BACK, PI * 0.5 * smoothstep(0.0, 1.0, nacelle)) if flying else Basis.IDENTITY
		for pivot: Node3D in root.get_meta("tilt_pods", []):
			pivot.basis = tilt
		for pivot: Node3D in pairs:
			pivot.basis = tilt * Basis(Vector3.RIGHT, angle if pivot.position.z < 0.0 else -angle)
			if pivot.has_meta("sweep"):
				(pivot.get_meta("sweep") as MeshInstance3D).visible = flying
	# Reset pooled and shore-based jets before fitting a visible deck approach.
	for port: Node3D in root.get_meta("vector_ports", []):
		port.rotation.z = 0.0
	if root.has_meta("lift_door"):
		(root.get_meta("lift_door") as Node3D).rotation.z = 0.0
		(root.get_meta("lift_fan") as Node3D).rotation.y = angle
	for pivot: Node3D in root.get_meta("gear", []):
		pivot.visible = flying and extension > 0.0
		var direction := -1.0 if pivot.name.begins_with("LandingGearPivotNose") else 1.0
		pivot.rotation.z = direction * (1.0 - smoothstep(0.0, 1.0, extension)) * PI * 0.5
	if root.has_meta("rotor_disc"):
		(root.get_meta("rotor_disc") as MeshInstance3D).visible = flying


static func relative_transform(mesh: MeshInstance3D, root: Node3D) -> Transform3D:
	var local := mesh.transform
	var parent := mesh.get_parent_node_3d()
	while parent != root:
		local = parent.transform * local
		parent = parent.get_parent_node_3d()
	return local


## Measure once with the wheels down and nacelles upright. A tiltrotor's
## unposed bounding box extends a long way below its wheels. Use transforms
## relative to the model, independent of the ship and the floating origin.
static func standing_bottom(root: Node3D) -> float:
	if root.has_meta("standing_bottom"):
		return root.get_meta("standing_bottom")
	var low := INF
	for mesh: MeshInstance3D in root.get_meta("model_meshes"):
		if mesh.visible:
			low = minf(low, (relative_transform(mesh, root) * mesh.get_aabb()).position.y)
	root.set_meta("standing_bottom", low)
	return low


## A transfer is already assigned to the receiving ship at lift-off. Until
## the aircraft leaves, the sending deck is still the nearest one.
static func nearby_base(unit: Unit) -> Unit:
	var dest := unit.recovery_base
	var home := unit.home
	if dest == null or not dest.alive or dest.departed:
		return home
	if home != null and home.alive and not home.departed:
		if unit.position.distance_squared_to(home.position) < unit.position.distance_squared_to(dest.position):
			return home
	return dest


## Metres ahead and to starboard of the flight deck origin. Use a
## painted circle clear of parked aircraft on the small flat-tops.
## FlatTop.spot_circles marks stations as fractions from the stern.
static func hover_spot(ship: PlatformSpec, slot := 0) -> Vector2:
	if slot > 0:
		match ship.id:
			"usn_lhd_wasp": return Vector2(27.0, -7.65)
			"usn_lha_america": return Vector2(ship.length_m * 0.16, -7.0)
			"fra_lhd_mistral": return Vector2(ship.length_m * -0.04, -2.0)
			"rn_cvf_queen_elizabeth": return Vector2(ship.length_m * -0.18, -20.0)
	match ship.id:
		"usn_lhd_wasp": return Vector2(0.0, -7.65)
		"usn_lha_america": return Vector2(ship.length_m * 0.06, -7.0)
		"fra_lhd_mistral": return Vector2(ship.length_m * 0.08, -2.0)
		"rn_cvf_queen_elizabeth": return Vector2(ship.length_m * 0.12, -20.0)
	return Vector2.ZERO


## Chart position in nautical miles and altitude in metres. Draw only
## our own landing against a visible friendly base. A stopped aircraft
## inside the final tolerance must not jump ahead on its old heading.
static func approach(a: Unit, records: Dictionary, elapsed: float) -> Vector3:
	var current := Vector3(a.position.x, a.position.y, a.altitude_m)
	var base := a.recovery_base
	if elapsed <= 0.0 or base == null or not base.alive or base.departed or base.faction != a.faction:
		return current
	var rec: Dictionary = records.get("u:%d" % base.id, {})
	if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != base or AviationManager.deck_closure(base) != "":
		return current
	const STEP := AviationManager.CYCLE_DT
	var next := AviationManager.approach_position(a, base, AviationManager.approach_speed(a, base), STEP)
	var goal := AviationManager.approach_altitude(a.state_timer_s - STEP, next, base)
	var height := move_toward(a.altitude_m, goal, maxf(a.spec.altitude_rate_m_s, 1.0) * STEP)
	return current.lerp(Vector3(next.x, next.y, height), clampf(elapsed / STEP, 0.0, 1.0))


## Flight altitude reaches zero at touchdown. A rendered deck can sit well above
## sea level. Ease the last few metres onto its actual surface, using only a
## friendly base already present in the displayed picture.
static func settle(unit: Unit, records: Dictionary, aircraft: Node3D, clearance: float, landings: Dictionary = {}, lead := 0.0, position := Vector2.INF) -> void:
	const Field := preload("res://scripts/ui/world_airfield.gd")
	const Art := preload("res://scripts/ui/world_light_points.gd")
	const CarrierMotion := preload("res://scripts/ui/world_carrier_motion.gd")
	var at := aircraft.position
	var base := nearby_base(unit)
	if base == null or base.spec == null or not base.alive or base.departed or base.faction != unit.faction:
		return
	var shore := Field.supports(base.spec.id)
	var fixed := not unit.spec.can_hover and Art.FLIGHT_DECKS.has(base.spec.id)
	var gap := (unit.position if position == Vector2.INF else position).distance_to(base.position)
	if not shore and gap > (CarrierMotion.RANGE_NM if fixed else DECK_RANGE_NM):
		return
	var rec: Dictionary = records.get("u:%d" % base.id, {})
	if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != base:
		return
	var slot: int = landings[base].get(unit, 0) if landings.has(base) else 0
	if fixed:
		var pad := Vector2.INF
		if unit.spec.flight_requirement() == "stovl":
			# A catapult deck reserves the centre spot for a helicopter
			# independently of its single fixed-wing recovery.
			pad = Vector2(30.0, -8.0) if base.spec.helicopter_recovery_spots() > 0 else hover_spot(base.spec, slot)
		CarrierMotion.settle(unit, base, rec, aircraft, clearance, lead, gap, pad)
		return
	if shore:
		if rec.entry.domain == "land" and rec.get("model_id") == base.spec.id:
			Field.settle(unit, base, rec, aircraft, clearance, slot, lead)
		return
	var host: Node3D = rec.root
	var contact := at
	if rec.entry.domain == "land":
		contact.y = host.position.y + rec.bounds.position.y * host.scale.y
	elif rec.entry.domain == "surface":
		if Art.HELIPADS.has(rec.model_id):
			var circle: Vector4 = Art.HELIPADS[rec.model_id]
			var offset := Vector3.ZERO
			if Art.LANDING_OFFSETS.has(rec.model_id) and landings.has(base):
				offset = Art.LANDING_OFFSETS[rec.model_id][slot]
			contact = host.transform * Vector3(circle.x + offset.x * circle.w, circle.y, circle.z + offset.y * circle.w)
		elif Art.FLIGHT_DECKS.has(rec.model_id):
			var fit: Vector4 = Art.FLIGHT_DECKS[rec.model_id]
			var pad := hover_spot(base.spec, slot) if unit.spec.can_hover else Vector2.ZERO
			contact = host.transform * Vector3(fit.x + pad.x * fit.w, fit.y, fit.z + pad.y * fit.w)
		else:
			if not host.has_meta("landing_surface"):
				var flight := host.find_child("flight_deck", true, false) as MeshInstance3D
				host.set_meta("landing_surface", (flight.transform * flight.get_aabb()) if flight != null else AABB())
			var deck: AABB = host.get_meta("landing_surface")
			if not deck.has_surface():
				return
			var local := host.transform.affine_inverse() * at
			local.y = deck.end.y
			contact.y = (host.transform * local).y
	else:
		return
	# Tip the nose up onto a tailwheel, and match the slope and
	# heading of a moving deck as a hovering flight settles.
	var sit := 1.0 - smoothstep(0.0, 12.0, at.y)
	if sit > 0.0 and unit.spec.can_hover:
		var size := aircraft.scale
		var rest: Vector2 = Art.TAILWHEELS.get(unit.spec.id, Vector2.ZERO)
		if rest != Vector2.ZERO:
			clearance = lerpf(clearance, -rest.y * size.x, sit)
		var flat := aircraft.basis.orthonormalized()
		var level := host.basis.orthonormalized() if rec.entry.domain == "surface" else Basis(Vector3.UP, aircraft.rotation.y)
		aircraft.basis = flat.slerp(level * Basis(Vector3.BACK, rest.x), sit).scaled(size)
		contact += (level.y - Vector3.UP) * clearance * sit
	var floor_height := contact.y + clearance
	var approach := maxf(AviationManager.FINAL_APPROACH_ALTITUDE_M, floor_height + 8.0)
	var fraction := clampf(1.0 - at.y / approach, 0.0, 1.0)
	if unit.spec.can_hover and rec.entry.domain == "surface":
		# The simulation starts the vertical descent within its horizontal
		# tolerance. Close the display offset above the deck, or the flight
		# can cross the bridge on its way to a bow or stern landing circle.
		var over_pad := 1.0 - smoothstep(AviationManager.LANDING_TOLERANCE_NM, DECK_RANGE_NM, gap)
		var low := 1.0 - smoothstep(AviationManager.FINAL_APPROACH_ALTITUDE_M, DECK_CEILING_M, at.y)
		fraction = low * over_pad
	# The simulation accepts a small horizontal tolerance. Keep the wheels
	# over the ship as it moves through the last few metres of descent.
	if not unit.spec.can_hover and unit.flight_state != Unit.FlightState.RECOVERING:
		contact = at
	var result := at.lerp(contact, fraction)
	result.y = at.y + floor_height * fraction
	aircraft.position = result
