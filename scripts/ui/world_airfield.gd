extends RefCounted
## The two fictional strips in tools/art/build_airfields.py share an
## authoring frame. X runs along the runway, Y is height above the turf
## and Z points away from the terminal. These are visual offsets only.

const Art := preload("res://scripts/ui/world_light_points.gd")
const MODERN := "shore_air_station"
const PERIOD := "cw90_airfield"
const POSTS := ["Tower", "Apron", "Runway"]
const SPAN := 2700.0
const VERGE := 5.0
const APRON := 0.56
const STRIP := 1.05
const TAXI := 0.71
const STRIP_Z := 132.0
const TAXI_Z := -13.0
const ROLL_S := 16.0
const ROLL_M := 900.0
const CLIMB_S := 44.0
# The headless art bake loads this script before the view and its autoloads.
const LANDING_TOLERANCE_M := AviationManager.LANDING_TOLERANCE_NM * 1852.0


static func supports(id: String) -> bool:
	return id == MODERN or id == PERIOD


static func deck(bounds: AABB) -> Vector4:
	var scale := bounds.size.x / SPAN
	return Vector4(0.0, bounds.position.y + (VERGE + APRON) * scale, 0.0, scale)


## The yellow stand lines are 112 m apart. Assign the first aircraft
## under the tower and alternate outwards. Reserve the taxiway.
static func stands(id: String) -> Array[Vector3]:
	var left := -676 if id == PERIOD else -791
	var stop := 518 if id == PERIOD else 770
	var centre := -116 if id == PERIOD else -119
	var out: Array[Vector3] = []
	for i in 18:
		var x := centre + (1 if i % 2 else -1) * ceili(i * 0.5) * 112
		if left <= x and x < stop:
			out.append(Vector3(x, -96, 90))
	return out


static func anchor(id: String, post: int, bounds: AABB) -> Array:
	var fit := deck(bounds)
	var point := Vector3(-118.0, 64.0 if id == PERIOD else 84.0, -220.0)
	var yaw := 48.0
	var pitch := -18.0
	if post == 1:
		point = Vector3(-177.0, 8.1, -143.0)
		yaw = 30.0
		pitch = -3.0
	elif post == 2:
		point = Vector3(185.0, 8.0, 70.0)
		yaw = 166.0
		pitch = -1.0
	point.y -= APRON
	return [point * fit.w + Vector3.UP * fit.y, yaw, pitch]


## Give each visible arrival its own stand on a friendly strip or ship.
## Retain the choice on the displayed base as neighbours finish or the
## list order changes. No unit references survive on a pooled model.
static func arrivals(airborne: Array[Dictionary], records: Dictionary, landings: Dictionary) -> void:
	var groups := {}
	for entry in airborne:
		var a: Unit = entry.get("unit")
		if entry.get("kind") != "own" or a == null or not a.alive or a.flight_state != Unit.FlightState.RECOVERING:
			continue
		var base := a.recovery_base if a.recovery_base != null else a.home
		if base == null or not base.alive or base.departed or a.faction != base.faction:
			continue
		var rec: Dictionary = records.get("u:%d" % base.id, {})
		if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != base or rec.model_id != base.spec.id:
			continue
		if not supports(rec.model_id) and not Art.FLIGHT_DECKS.has(rec.model_id):
			continue
		if not groups.has(base):
			groups[base] = []
		groups[base].append(a)
	for base: Unit in groups:
		var rec: Dictionary = records["u:%d" % base.id]
		var previous: Dictionary = rec.get("stands", {})
		var uses := {}
		var slots := {}
		var incoming: Array = groups[base]
		incoming.sort_custom(func(a: Unit, b: Unit) -> bool: return a.id < b.id)
		for a: Unit in incoming:
			if previous.has(a.id):
				uses[previous[a.id]] = true
				slots[a] = previous[a.id]
		var assigned := {}
		for a: Unit in incoming:
			if not slots.has(a):
				var spot := 0
				while uses.has(spot):
					spot += 1
				slots[a] = spot
				uses[spot] = true
			assigned[a.id] = slots[a]
		rec["stands"] = assigned
		landings[base] = slots


## A flight can be raised to the chart's maximum island elevation on
## the same tick it leaves the runway. The observer uses a finer relief
## mesh. Start the climb at the painted strip on that mesh. The initial
## endurance change gives a continuous estimate even across save/load.
static func departing(a: Unit) -> bool:
	if a == null or a.flight_state != Unit.FlightState.AIRBORNE or a.tanking_on != null:
		return false
	var base := a.home
	if base == null or base.spec == null or not supports(base.spec.id) or a.recovery_base == base:
		return false
	if not base.alive or base.departed or a.faction != base.faction:
		return false
	return a.fuel_s >= a.spec.endurance_s - CLIMB_S and a.position.distance_squared_to(base.position) < 16.0


## Return the height for the aircraft pose and the ground offset separately.
## The runway's horizontal alignment ends sooner than the climb. Removing
## the site's height with it would make a climbing aircraft dip downhill.
static func climb_profile(a: Unit, records: Dictionary, altitude: float, cycle_s := 0.0) -> Vector2:
	if not departing(a):
		return Vector2(altitude, 0.0)
	var rec: Dictionary = records.get("u:%d" % a.home.id, {})
	if rec.is_empty() or rec.entry.kind != "own" or rec.entry.unit != a.home or rec.model_id != a.home.spec.id:
		return Vector2(altitude, 0.0)
	var elapsed := maxf(0.0, a.spec.endurance_s - a.fuel_s) + cycle_s * a.spec.fuel_burn_rate(a.speed_kn)
	var initial := 0.0 if a.spec.can_hover else AviationManager.DEPARTURE_ALTITUDE_M
	var climb := initial + elapsed * a.spec.altitude_rate_m_s * 1.18
	var distance := a.position.distance_to(a.home.position)
	var release := maxf(smoothstep(8.0, CLIMB_S, elapsed), smoothstep(0.4, 4.0, distance))
	var ground := turf(rec.root, deck(rec.bounds))
	return Vector2(lerpf(minf(altitude, climb), altitude, release), ground * (1.0 - release))


static func turf(host: Node3D, fit: Vector4) -> float:
	return host.position.y + (fit.y - APRON * fit.w) * host.scale.y


## A shore base occupies one point in the simulation. Give its model a
## continuous last leg over the marked strip, with a short roll to rest.
## Departure starts where the countdown animation left the wheels.
static func settle(a: Unit, base: Unit, rec: Dictionary, plane: Node3D, clearance: float, slot: int, lead: float) -> void:
	var inbound := a.flight_state == Unit.FlightState.RECOVERING and (a.recovery_base == null or a.recovery_base == base)
	var leaving := a.home == base and departing(a)
	if not inbound and not leaving:
		return
	var host: Node3D = rec.root
	var frame := host.basis.orthonormalized()
	var at := plane.position
	var local := frame.transposed() * (at - host.position)
	var metres := Vector2(local.x, local.z).length()
	var blend := (1.0 - smoothstep(110.0, 290.0, at.y)) * (1.0 - smoothstep(1450.0, 4150.0, metres))
	if leaving:
		blend *= 1.0 - smoothstep(AviationManager.DEPARTURE_ALTITUDE_M, 180.0, at.y)
		var elapsed := a.spec.endurance_s - a.fuel_s + lead * a.spec.fuel_burn_rate(a.speed_kn)
		blend *= 1.0 - smoothstep(8.0, 20.0, elapsed)
	if blend <= 0.0:
		return
	var fit := deck(rec.bounds)
	var ground := turf(host, fit) if inbound else 0.0
	var size := plane.scale
	var target := frame
	var pos := Vector3(local.x, at.y, local.z)
	if a.spec.can_hover:
		var rest: Vector2 = Art.TAILWHEELS.get(a.spec.id, Vector2.ZERO)
		var sit := 1.0 - smoothstep(0.0, 8.0, at.y)
		if rest != Vector2.ZERO:
			clearance = lerpf(clearance, -rest.y * size.x, sit)
		target = Basis(Vector3.UP, plane.rotation.y) * Basis(Vector3.BACK, rest.x * sit)
		if inbound:
			var line := 1.0 - smoothstep(LANDING_TOLERANCE_M, 740.0, metres)
			pos.x = lerpf(local.x, 110.0 * (slot + 1), line)
			pos.z = lerpf(local.z, TAXI_Z, line)
			# Clear the terminal until above the taxiway.
			pos.y = maxf(pos.y, 131.0 * smoothstep(0.03, 0.29, 1.0 - line))
		else:
			pos.z += TAXI_Z
		pos.y += TAXI
	elif inbound:
		# The timer can outlast the trip to the chart symbol. Continue
		# along the runway while the game completes the recovery.
		var left := maxf(0.0, a.state_timer_s - lead)
		var cycle := maxf(1.0, AviationManager.approach_time(a.spec, base))
		var distance := maxf(metres - LANDING_TOLERANCE_M, SPAN * left / cycle)
		var direction := 1.0 if frame.x.dot(plane.basis.x) >= 0.0 else -1.0
		if direction < 0:
			target *= Basis(Vector3.UP, PI)
		pos.x = direction * (880.0 - 205.0 * slot - distance)
		pos.z = STRIP_Z
		var glide := maxf(0.0, 0.087 * (distance - 265.0))
		pos.y = STRIP + maxf(glide, at.y - AviationManager.FINAL_APPROACH_ALTITUDE_M)
		target *= Basis(Vector3.BACK, 0.045 * smoothstep(0.0, 8.0, glide))
	else:
		pos.z += STRIP_Z
		pos.y += STRIP
		target *= Basis(Vector3.BACK, 0.09)
	pos.y += ground + clearance - host.position.y
	plane.position = at.lerp(host.position + frame * pos, blend)
	plane.basis = plane.basis.orthonormalized().slerp(target, blend).scaled(size)


## One pool for the selected station. Five or six short, unshadowed cones
## at the hangar poles illuminate aircraft as well as the pavement.
class Floodlights extends Node3D:
	var _lamps: Array[SpotLight3D] = []
	var _station := ""

	func show_apron(id: String, scale_m: float, power: float) -> void:
		var poles := [-554, -404, -218, 211, 357] if id == PERIOD else [-638, -440, -238, 185, 370, 569]
		if _station != id:
			_station = id
			while _lamps.size() < poles.size():
				var light := SpotLight3D.new()
				light.spot_angle = 58.0
				light.spot_attenuation = 0.47
				light.spot_angle_attenuation = 0.86
				light.spot_range = 233.0
				light.light_color = Color(1.0, 0.88, 0.69)
				light.light_specular = 0.25
				_lamps.append(light)
				add_child(light)
			for i in _lamps.size():
				_lamps[i].visible = i < poles.size()
				if i >= poles.size():
					continue
				var x: int = poles[i]
				var turn := 0.72 if i == 2 else (-0.67 if i == 3 else 0.0)
				var aim := Basis.looking_at(Vector3(turn, -0.35, 1.0), Vector3.UP)
				var start := Vector3(x, 34.0 - APRON, -182.0) * scale_m
				_lamps[i].transform = Transform3D(aim, start)
		visible = true
		for light in _lamps:
			light.light_energy = power * 12.0
