extends RefCounted
## A displayed aircraft's attitude. The model can go back to the pool, but these
## samples belong to this observation only. Angles are radians in the +X nose frame.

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
	if paused:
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
			["tilt_pods", "TiltPodPivot"], ["tilt_rotors", "TiltRotorPivot"]]:
		root.set_meta(pair[0], root.find_children(pair[1] + "*", "Node3D", true, false))


## Mount the blur on each actual rotor. The separate nacelles turn with the
## blade axes, while the blur turns with the blades. Only authored parts qualify.
static func add_sweeps(root: Node3D, plane: PlaneMesh, material: ShaderMaterial) -> void:
	for rotor: Node3D in root.get_meta("tilt_rotors", []):
		var blades := rotor.find_child("rubber*", true, false) as MeshInstance3D
		if blades == null:
			continue
		var radius := 0.0
		for point: Vector3 in blades.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			radius = maxf(radius, Vector2(point.y, point.z).length())
		var disc := MeshInstance3D.new()
		disc.name = "Sweep"
		disc.mesh = plane
		disc.material_override = material
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position.x = blades.get_aabb().get_center().x
		disc.rotation.z = -PI * 0.5
		disc.scale = Vector3.ONE * radius
		rotor.add_child(disc)
		rotor.set_meta("sweep", disc)


static func animate(root: Node3D, phase: float, extension: float, flying: bool, nacelle := 0.0) -> void:
	var angle := phase if flying else 0.0
	for pivot: Node3D in root.get_meta("propellers", []):
		pivot.rotation.x = angle
	for pivot: Node3D in root.get_meta("rotors", []):
		pivot.rotation.y = angle
	for pivot: Node3D in root.get_meta("tail_rotors", []):
		var axis := Vector3.BACK
		if not pivot.name.begins_with("TailRotorPivotFlat"):
			axis = axis.rotated(Vector3.RIGHT, deg_to_rad(-16.0))
		pivot.basis = Basis(axis, angle * 2.0)
	var pairs: Array = root.get_meta("tilt_rotors", [])
	if not pairs.is_empty():
		var tilt := Basis(Vector3.BACK, PI * 0.5 * smoothstep(0.0, 1.0, nacelle)) if flying else Basis.IDENTITY
		for pivot: Node3D in root.get_meta("tilt_pods", []):
			pivot.basis = tilt
		for pivot: Node3D in pairs:
			pivot.basis = tilt * Basis(Vector3.RIGHT, angle if pivot.position.z < 0.0 else -angle)
			if pivot.has_meta("sweep"):
				(pivot.get_meta("sweep") as MeshInstance3D).visible = flying
	for pivot: Node3D in root.get_meta("gear", []):
		pivot.visible = flying and extension > 0.0
		var direction := -1.0 if pivot.name.begins_with("LandingGearPivotNose") else 1.0
		pivot.rotation.z = direction * (1.0 - smoothstep(0.0, 1.0, extension)) * PI * 0.5
	if root.has_meta("rotor_disc"):
		(root.get_meta("rotor_disc") as MeshInstance3D).visible = flying


## Flight altitude reaches zero at touchdown. A rendered deck can sit well above
## sea level. Ease the last few metres onto its actual surface, using only a
## friendly base already present in the displayed picture.
static func landing_height(unit: Unit, records: Dictionary, at: Vector3, clearance: float) -> float:
	var base := unit.recovery_base if unit.recovery_base != null else unit.home
	if base == null or unit.position.distance_to(base.position) > 0.2:
		return at.y
	var rec: Dictionary = records.get("u:%d" % base.id, {})
	if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != base:
		return at.y
	var host: Node3D = rec.root
	var surface := 0.0
	if rec.entry.domain == "land":
		surface = host.position.y + rec.bounds.position.y * host.scale.y
	elif rec.entry.domain == "surface":
		if not host.has_meta("landing_surface"):
			var deck := host.find_child("flight_deck", true, false) as MeshInstance3D
			host.set_meta("landing_surface", (deck.transform * deck.get_aabb()) if deck != null else AABB())
		var deck: AABB = host.get_meta("landing_surface")
		if not deck.has_surface():
			return at.y
		var local := host.transform.affine_inverse() * at
		local.y = deck.end.y
		surface = (host.transform * local).y
	else:
		return at.y
	var floor_height := surface + clearance
	var approach := maxf(AviationManager.FINAL_APPROACH_ALTITUDE_M, floor_height + 8.0)
	return at.y + floor_height * clampf(1.0 - at.y / approach, 0.0, 1.0)
