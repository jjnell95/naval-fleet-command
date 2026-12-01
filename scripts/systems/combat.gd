class_name Combat
## Engagement geometry and probability. Static functions, no randomness, and no state beyond the
## plot the launch discipline reads (`picture_source`).

const LEAD_MAX_ITER := 4
## An aircraft that sees a missile coming turns away and runs, and a missile fired at the edge of
## its range then runs out of fuel short of it. Against an air target the usable range is the
## no-escape range (`air_no_escape_range_nm`), never below this fraction of the reach: inside it
## even a runner is taken on, beyond it a shot the sums say can be outrun is not thrown away.
## GAMEPLAY_ESTIMATE.
const AIR_ESCAPE_FLOOR := 0.35
## Seconds an aircraft takes to see a shot coming and start its turn away, as the shooter's sums
## allow for it. An aircraft with a warning receiver does better than this, which is the margin a
## shot taken at the very edge of the no-escape range can be beaten by. GAMEPLAY_ESTIMATE.
const AIR_REACTION_S := 2.0
## The turn rate assumed for an aircraft whose type the plot does not know, and, for one the plot
## shows going at a jet's speed (AIR_DEFAULT_JET_KN or more), the power and top speed it is
## assumed to have in hand: an unidentified fast mover runs like a fighter until it is known not to
## be one, or shots are thrown at it that it simply outruns. GAMEPLAY_ESTIMATE.
const AIR_DEFAULT_TURN_DEG_S := 6.0
const AIR_DEFAULT_JET_KN := 300.0
const AIR_DEFAULT_ACCEL_KN_S := 5.0
const AIR_DEFAULT_TOP_KN := 1000.0
const TORPEDO_EVASION_BENEFIT := 0.45
const BMD_INTERCEPTOR_ADVANTAGE := 0.45  # GAMEPLAY_ESTIMATE

## The plot a shot is checked against for protected traffic when the caller hands none in: the
## track manager of the engagement being fought, set by the WeaponManager it is wired to. A seeker
## cannot tell a merchant from a warship, so the side's own picture has to before the round leaves.
static var picture_source: TrackManager
## Protected traffic stops a shot when it lies this close to where the target should be, beyond
## the plot errors and the target's own movement. The speeds are what a contact with no course
## and speed on the plot is taken to be capable of. GAMEPLAY_ESTIMATE.
const PROTECTED_GUARD_NM := 1.0
const PROTECTED_ASSUMED_SPEED_KN := {"surface": 20.0, "subsurface": 20.0, "air": 450.0}


## Lead intercept point against a track's estimated motion. Falls back to the raw track position
## when kinematics are not yet estimated.
static func intercept_point(launch_pos: Vector2, weapon_speed_kn: float, track_pos: Vector2, course_deg: float, target_speed_kn: float, has_kinematics: bool) -> Vector2:
	if not has_kinematics or target_speed_kn <= 0.1 or weapon_speed_kn <= 0.0:
		return track_pos
	var velocity := Geo.heading_to_vector(course_deg) * Geo.knots_to_nm_per_s(target_speed_kn)
	var offset := track_pos - launch_pos
	var speed := Geo.knots_to_nm_per_s(weapon_speed_kn)
	var a := velocity.length_squared() - speed * speed
	var b := 2.0 * offset.dot(velocity)
	var c := offset.length_squared()
	var time := INF
	if absf(a) < 0.00000001:
		if b < -0.00000001:
			time = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			for candidate: float in [(-b - sqrt(disc)) / (2.0 * a), (-b + sqrt(disc)) / (2.0 * a)]:
				if candidate >= 0.0:
					time = minf(time, candidate)
	return track_pos + velocity * time if is_finite(time) else Vector2.INF



## Flight profiles that have to get there over the water. A sea-skimmer, a gun round on a flat
## trajectory and a torpedo all stop at a coastline; a cruise missile at 8000 m, a ballistic round
## and an exoatmospheric interceptor do not. GAMEPLAY_ESTIMATE: the split is by profile alone,
## because a round carries no altitude of its own — the simplification is that every "high"
## weapon clears every hill.
const SURFACE_BOUND_PROFILES := ["sea_skimming", "direct", "subsurface"]


static func profile_is_surface_bound(spec: WeaponSpec) -> bool:
	# A "direct" air-to-air or anti-air round is fired at something in the air and flies at its
	# height, not along the ground: a short-range dogfight missile shot across a headland, or a
	# point-defence round at a helicopter over the coast, is not a sea-skimmer.
	if spec.type in ["aam", "sam", "ciws"] and spec.profile == "direct":
		return false
	return SURFACE_BOUND_PROFILES.has(spec.profile)


## Whether the path a round would actually fly crosses land. Tested against the lead point rather
## than the track, so the check and the firing solution drawn on the map agree; and against the
## coastline itself, which is what stops the round in flight, so a shot that is cleared here is
## not then flown into a headland the coarser chart of ground heights had missed.
static func crosses_land(shooter: Unit, spec: WeaponSpec, track: Track) -> bool:
	if Terrain.is_empty() or not profile_is_surface_bound(spec):
		return false
	# A target ashore is reached by crossing the coast, and a battery ashore fires out over its
	# own; neither is a line-of-fire problem. Whether the round then gets there is decided in
	# flight, against the ground it actually meets.
	if track.domain == "land" or shooter.spec.domain == "land":
		return false
	var aim := intercept_point(shooter.position, spec.speed_kn, track.position, track.course_deg, track.speed_kn, track.has_kinematics)
	return not Terrain.sea_leg_clear(shooter.position, aim)


## Whether `shooter` may fire `spec` at `track` right now. Returns {ok, reason, range_nm}.
## `picture` is the plot the shot is checked against for protected traffic; without one the
## engagement's own (`picture_source`) is read.
static func check_engagement(shooter: Unit, spec: WeaponSpec, track: Track, reserved_round := false, picture: TrackManager = null) -> Dictionary:
	var out := {"ok": false, "reason": "", "range_nm": 0.0}
	if shooter == null or spec == null or track == null:
		out["reason"] = "NO TARGET"
		return out
	if track.confirmed_destroyed:
		out["reason"] = "TARGET DESTROYED"
		return out
	out["range_nm"] = shooter.position.distance_to(track.position)
	if not shooter.alive:
		out["reason"] = "UNIT LOST"
		return out
	if not reserved_round and shooter.magazine_count(spec.id) <= 0:
		out["reason"] = "MAGAZINE EMPTY"
		return out
	if not shooter.can_fire():
		out["reason"] = "LAUNCHERS DAMAGED"
		return out
	if shooter.roe == Unit.Roe.HOLD:
		out["reason"] = "WEAPONS HOLD"
		return out
	if track.status == Track.Status.LOST:
		out["reason"] = "TRACK LOST"
		return out
	if not track.visible_to(shooter):
		out["reason"] = "TRACK NOT HELD / OFF LINK"
		return out
	# A stale plot is where the contact was: a round laid on it finds empty sea, or whatever else
	# has come into the basket since. A torpedo (thrown or swum) searches about the datum and an
	# anti-radiation missile listens for the emitter, so neither needs a current fix; nor does a
	# site ashore, which stays where it was plotted.
	var searches_datum := spec.is_torpedo() or spec.delivery_payload_id != "" or spec.is_anti_radiation()
	if track.status == Track.Status.STALE and track.domain != "land" and not searches_datum:
		out["reason"] = "NO CURRENT FIX"
		return out
	if track.identity in ["NEUTRAL", "FRIENDLY"]:
		out["reason"] = "PROTECTED IDENTITY"
		return out
	if shooter.roe == Unit.Roe.TIGHT and track.identity != "HOSTILE":
		out["reason"] = "IDENTIFY CONTACT / WEAPONS TIGHT"
		return out
	if spec.is_anti_radiation() and not track.radiating() and track.domain != "air" and track.domain != "subsurface":
		out["reason"] = "CONTACT NOT RADIATING"
		return out
	if not suits_track(spec, track):
		out["reason"] = "WRONG WEAPON FOR CONTACT"
		return out
	var d := shooter.position.distance_to(track.position)
	out["range_nm"] = d
	var max_range := effective_range_nm(shooter, spec)
	if d > max_range:
		out["reason"] = "OUT OF RANGE"
		return out
	if d < minimum_range_nm(spec):
		out["reason"] = "TOO CLOSE"
		return out
	# A torpedo searches down a bearing and an anti-radiation missile rides one in; nothing else
	# can be laid on a contact with no range.
	if track.is_bearing_only() and not spec.is_torpedo() and not spec.is_anti_radiation():
		out["reason"] = "BEARING ONLY / NO RANGE SOLUTION"
		return out
	# A position worked up from bearings is a fair guess at a ship; at an aircraft covering eight
	# miles a minute it is no fire-control solution at all.
	if track.domain == "air" and track.bearing_only:
		out["reason"] = "NO RADAR FIX ON AIRCRAFT"
		return out
	var aim := intercept_point(shooter.position, spec.speed_kn, track.position, track.course_deg, track.speed_kn, track.has_kinematics)
	if not aim.is_finite():
		out["reason"] = "NO INTERCEPT SOLUTION"
		return out
	out["aim_point"] = aim
	out["flight_range_nm"] = shooter.position.distance_to(aim)
	out["flight_time_s"] = time_of_flight_s(spec, out["flight_range_nm"])
	if float(out["flight_range_nm"]) > max_range:
		out["reason"] = "INTERCEPT BEYOND WEAPON RANGE"
		return out
	# The range the target is at now, against the range it could still be caught from if it turned
	# and ran the moment it saw the shot: the lead point allows for the course it holds, this is the
	# margin for the turn it has yet to make.
	if track.domain == "air" and d > air_no_escape_range_nm(spec, track, shooter.position, max_range):
		out["reason"] = "TARGET CAN OUTRUN THE SHOT"
		return out
	if crosses_land(shooter, spec, track):
		out["reason"] = "NO LINE OF FIRE"
		return out
	if picture == null and is_instance_valid(picture_source):
		picture = picture_source
	if picture != null and protected_contact_in_basket(shooter, spec, track, aim, picture.tracks_for(shooter)) != null:
		out["reason"] = "NEUTRAL IN THE LINE OF FIRE"
		return out
	var arc := firing_arc_check(shooter, spec, aim)
	if not arc.ok:
		out["reason"] = "MOUNT MASKED / ATTACK TO UNMASK"
		out["unmask_heading_deg"] = arc.heading_deg
		return out
	out["ok"] = true
	out["reason"] = "IN ENVELOPE"
	return out


## The contact the shooter's side holds as neutral or friendly that this shot could take instead
## of its target, or null. A seeker takes what lies nearest its aim point, so protected traffic is
## at risk where it competes with the target for that place: within the weapon's acquisition
## basket, and no further from the aim point than the solution can be wrong by (protected_spread_nm).
## A torpedo searches the whole run in from where its seeker comes on, so for it the same margin
## is taken along that run. Read from the held picture only: a merchant nobody has identified does
## not stop a shot, which is the reason to identify before shooting. A plot that does not hold the
## contact being shot at is some other engagement's and says nothing.
static func protected_contact_in_basket(shooter: Unit, spec: WeaponSpec, track: Track, aim: Vector2, held_tracks: Array) -> Track:
	if spec.is_anti_radiation():
		return null  # it hears only the other side's radars
	# A rocket-thrown torpedo searches with the torpedo's seeker, round where it enters the water.
	var seeker := spec
	if spec.delivery_payload_id != "":
		var payload := DataDB.weapon(spec.delivery_payload_id)
		if payload != null:
			seeker = payload
	var radius := seeker.acquisition_radius_nm()
	var spread := protected_spread_nm(spec, track, shooter.position.distance_to(aim))
	var from := aim
	if spec.is_torpedo():
		var run := aim - shooter.position
		from = shooter.position + run.limit_length(minf(spec.run_to_enable_nm, run.length()))
	var listed := false
	var at_risk: Track = null
	for held: Track in held_tracks:
		if held == track:
			listed = true
			continue
		if at_risk != null or held.identity not in ["NEUTRAL", "FRIENDLY"]:
			continue
		if held.status == Track.Status.LOST or held.confirmed_destroyed or held.is_bearing_only():
			continue
		if held.domain != "" and not suits_track(seeker, held):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(held.position, from, aim)
		if held.position.distance_to(nearest) <= minf(radius, spread + maxf(held.position_error_nm, 0.0)):
			at_risk = held
	return at_risk if listed else null


## How far from the aim point the target of this shot may turn out to be when the seeker opens:
## the error of its plot, the distance it can cover while a round that takes no updates is on its
## way, and a fixed margin (PROTECTED_GUARD_NM). Traffic inside this is as likely to be taken as
## the target; traffic further out is passed over for whatever is nearer the aim point.
static func protected_spread_nm(spec: WeaponSpec, track: Track, flight_range_nm: float) -> float:
	var spread := PROTECTED_GUARD_NM + maxf(track.position_error_nm, 0.0)
	if not spec.supports_midcourse_updates():
		var speed := track.speed_kn if track.has_kinematics else float(PROTECTED_ASSUMED_SPEED_KN.get(track.domain, 0.0))
		spread += Geo.knots_to_nm_per_s(speed) * time_of_flight_s(spec, flight_range_nm)
	return spread


## Each authored mount contributes a relative center bearing and a half-width. Multiple mounts
## form a union of arcs; unlisted weapons are unrestricted. A real VLS fit never needs hull
## unmasking. Mechanical launcher arcs are platform data, not a restriction on every SAM.
static func firing_arc_check(shooter: Unit, spec: WeaponSpec, aim: Vector2) -> Dictionary:
	var result := {"ok": true, "heading_deg": shooter.heading_deg}
	if spec.vls_pack > 0 and shooter.spec.vls_cells > 0:
		return result
	var arcs: Array = shooter.spec.weapon_mount_arcs.get(spec.id, [])
	if arcs.is_empty():
		return result
	var bearing := Geo.bearing_deg(shooter.position, aim)
	var relative := Geo.heading_delta(shooter.heading_deg, bearing)
	var best_turn := INF
	for arc: Vector2 in arcs:
		var offset := Geo.heading_delta(arc.x, relative)
		if absf(offset) <= arc.y:
			return result
		# Aim a few degrees inside the nearest edge so motion between rounds does not chatter.
		var safe_half := maxf(arc.y - 5.0, 0.0)
		var turn := offset - clampf(offset, -safe_half, safe_half)
		if absf(turn) < absf(best_turn):
			best_turn = turn
	result.ok = false
	result.heading_deg = fposmod(shooter.heading_deg + best_turn, 360.0)
	return result


## A point on the shooter's side of the target at the standoff distance, swung round the target in
## steps when the direct one is on land. Shared by the AI's approach and the player's Attack task.
const STANDOFF_ARC_DEG: Array[float] = [0.0, 25.0, 50.0, 75.0, 100.0, 130.0, 160.0]


static func standoff_point(from: Vector2, target_pos: Vector2, standoff_nm: float) -> Vector2:
	var offset := (from - target_pos).normalized() * standoff_nm
	if offset.length() < 0.001:
		offset = Vector2(0.0, -standoff_nm)
	if Terrain.is_empty():
		return target_pos + offset
	for step: float in STANDOFF_ARC_DEG:
		for side: float in [1.0, -1.0]:
			var candidate := target_pos + offset.rotated(deg_to_rad(step * side))
			if not Terrain.is_land(candidate):
				return candidate
	return target_pos + offset


## A sea point within `standoff_nm` of the target from which a surface-bound round has an open
## line to it: rings round the target at the shooter's own range and at fractions of the standoff,
## each swung both ways from the shooter's bearing. Of those, the one nearest the shooter that it
## can get to. A hull (`by_sea`) takes one it can sail straight to before any other, so a point
## with a perfect line of fire on the far side of a peninsula is not chosen over a short move along
## the near shore; with none of those, the nearest it has a way round the coast to, provided the
## way round is a detour and not a voyage. Vector2.INF when the coast leaves none, which ends an
## attack rather than parking it behind a headland.
const CLEARING_ROUTE_TRIES := 4
## The longest way round worth sailing for a line of fire, as a multiple of the straight distance
## plus an allowance. GAMEPLAY_ESTIMATE.
const CLEARING_DETOUR_FACTOR := 3.0
const CLEARING_DETOUR_NM := 10.0


static func clear_standoff_point(from: Vector2, target_pos: Vector2, standoff_nm: float, by_sea := true) -> Vector2:
	if Terrain.is_empty():
		return standoff_point(from, target_pos, standoff_nm)
	var bearing := (from - target_pos).normalized()
	if bearing.length() < 0.001:
		bearing = Vector2(0.0, -1.0)
	var rings: Array[float] = [standoff_nm, standoff_nm * 0.75, standoff_nm * 0.5, standoff_nm * 0.3]
	var range_nm := from.distance_to(target_pos)
	if range_nm < standoff_nm:
		rings.append(range_nm)
	var best := Vector2.INF
	var best_d := INF
	var round_the_coast: Array = []
	for ring: float in rings:
		for step: float in STANDOFF_ARC_DEG:
			for side: float in [1.0, -1.0]:
				var candidate := target_pos + bearing.rotated(deg_to_rad(step * side)) * ring
				var d := from.distance_squared_to(candidate)
				if d >= best_d or Terrain.is_land(candidate) or Terrain.first_land_contact(candidate, target_pos) >= 0.0:
					continue
				if by_sea and not Terrain.sea_leg_clear(from, candidate):
					round_the_coast.append([d, round_the_coast.size(), candidate])
					continue
				best = candidate
				best_d = d
	if best.is_finite() or round_the_coast.is_empty():
		return best
	# Nothing in a straight line. The search for a way round is bounded: the few nearest, in turn.
	round_the_coast.sort()
	for i in mini(round_the_coast.size(), CLEARING_ROUTE_TRIES):
		var candidate: Vector2 = round_the_coast[i][2]
		var route := Terrain.sea_route(from, candidate)
		if not route.is_empty() and Terrain.route_length_nm(from, route) <= from.distance_to(candidate) * CLEARING_DETOUR_FACTOR + CLEARING_DETOUR_NM:
			return candidate
	return Vector2.INF


## The no-escape range: how far off an aircraft can be and still be caught if it turns and runs the
## moment it sees the shot. It holds its course for AIR_REACTION_S, then turns until the shooter is
## dead astern at its type's turn rate, building speed toward its type's top speed as it goes
## (coming straight in, the turn gains it time but no distance), and runs, while the missile flies
## its whole reach. Read from the plot and the catalogue entry for the reported class, never from
## the aircraft itself; a type the plot does not know turns like a fighter, and runs like one if
## the plot has it at a jet's speed, at the plot's speed otherwise. Never below AIR_ESCAPE_FLOOR of
## the reach. GAMEPLAY_ESTIMATE.
static func air_no_escape_range_nm(spec: WeaponSpec, track: Track, from: Vector2, reach := -1.0) -> float:
	if reach < 0.0:
		reach = spec.max_range_nm
	if track == null or track.domain != "air" or spec.speed_kn <= 0.0 or spec.is_gun():
		return reach
	var speed := track.speed_kn if track.has_kinematics else 0.0
	var top := speed
	var turn_rate := AIR_DEFAULT_TURN_DEG_S
	var accel := 0.0
	var known := _reported_platform(track)
	if known != null:
		# A plot's speed lags badly behind an aircraft that has just turned about: for a minute it
		# shows a jet at a helicopter's pace. A type that cannot hover is at its cruising speed at
		# least, whatever the smoothed plot says.
		if not track.has_kinematics or not known.can_hover:
			speed = maxf(speed, known.cruise_speed_kn)
		top = maxf(speed, known.max_speed_kn)
		turn_rate = maxf(known.turn_rate_deg_s, 0.1)
		accel = known.accel_kn_s
	elif speed >= AIR_DEFAULT_JET_KN:
		top = maxf(speed, AIR_DEFAULT_TOP_KN)
		accel = AIR_DEFAULT_ACCEL_KN_S
	# Degrees between its course and straight away from the shooter. With no course on the plot it is
	# taken to be running already, which costs the shot the most.
	var off := 0.0
	if track.has_kinematics:
		off = absf(Geo.heading_delta(Geo.bearing_deg(from, track.position), track.course_deg))
	# The largest gap the missile can close at any moment of its flight: what it has flown, less
	# what the aircraft has opened by then (negative while it is still coming in).
	var flight_s := reach / spec.speed_kn * 3600.0
	var best := 0.0
	var opened := 0.0
	var second := 0.0
	while second < flight_s:
		var dt := minf(1.0, flight_s - second)
		if second >= AIR_REACTION_S:
			off = maxf(off - turn_rate * dt, 0.0)
			speed = minf(speed + accel * dt, top)
		opened += speed * cos(deg_to_rad(off)) * dt / 3600.0
		second += dt
		best = maxf(best, spec.speed_kn * second / 3600.0 - opened)
	return clampf(best, AIR_ESCAPE_FLOOR * reach, reach)


## The catalogue entry for the plot's reported class, or null when the class is not known.
static func _reported_platform(track: Track) -> PlatformSpec:
	if track.classification < Track.Classification.CLASS_KNOWN:
		return null
	var pid := MapSymbols.platform_for_class(track.known_class, track.known_category)
	return DataDB.platform(pid) if pid != "" else null


## The closest a shot may be taken from. A torpedo's seeker is off until it has run out to its
## enable point, so one fired inside that, and a margin for the plot, passes the target blind.
const TORPEDO_ENABLE_MARGIN_NM := 0.3


static func minimum_range_nm(spec: WeaponSpec) -> float:
	if spec.is_torpedo():
		return maxf(spec.min_range_nm, spec.run_to_enable_nm + TORPEDO_ENABLE_MARGIN_NM)
	return spec.min_range_nm


## Unpowered bombs depend on the launch aircraft height. All numbers are gameplay tuning.
static func effective_range_nm(shooter: Unit, spec: WeaponSpec) -> float:
	if spec.type == "bomb":
		return minf(spec.max_range_nm, maxf(shooter.altitude_m, 0.0) / 1000.0)
	return spec.max_range_nm


## Probability that one interceptor destroys one incoming round. Fast, low-flying or stealthy
## rounds carry a higher `defensive_difficulty` and are correspondingly harder to stop.
static func intercept_probability(interceptor: WeaponSpec, threat: WeaponSpec) -> float:
	if interceptor.base_pk <= 0.0:
		return 0.0  # a weapon with no listed effectiveness cannot intercept
	var difficulty := threat.defensive_difficulty
	# A ballistic round is a very hard problem for a missile built for the atmosphere, and a
	# tractable one for an interceptor built to meet it outside it.
	if threat.profile == "ballistic" and interceptor.profile == "exoatmospheric":
		difficulty *= BMD_INTERCEPTOR_ADVANTAGE
	# The floor keeps very difficult rounds from becoming outright immune.
	return clampf(interceptor.base_pk / maxf(difficulty, 0.1), 0.05, 0.95)


## Gunfire is not a guided weapon's single-shot chance. A shell takes its whole time of flight to
## arrive at a point laid before it left the barrel: the chance falls away with the range, to
## GUN_PK_AT_MAX_RANGE of the rated figure at the limit of the gun's reach, and with the speed of
## a target that can move off that point, halving at GUN_SPEED_HALVING_KN. A quarter at the limit
## leaves even a stopped ship at a gun's full reach hit by fewer than one round in five, so long
## gunnery is a matter of weight of fire. GAMEPLAY_ESTIMATE.
const GUN_PK_AT_MAX_RANGE := 0.25
const GUN_SPEED_HALVING_KN := 60.0


static func gun_accuracy_factor(spec: WeaponSpec, target: Unit, range_nm: float) -> float:
	var range_factor := 1.0
	if range_nm >= 0.0 and spec.max_range_nm > 0.0:
		range_factor = lerpf(1.0, GUN_PK_AT_MAX_RANGE, clampf(range_nm / spec.max_range_nm, 0.0, 1.0))
	return range_factor / (1.0 + maxf(target.speed_kn, 0.0) / GUN_SPEED_HALVING_KN)


## A guided round against an aircraft (air_hit_terms). The chance is the weapon's rating times one
## factor for each thing that decides the endgame; each factor is a named constant here. The
## figures are GAMEPLAY_ESTIMATE, set against the broad public record of missile combat: a few
## tenths against a tactical aircraft that is warned, manoeuvring and carrying a self-protection
## suite, less at the end of a round's reach, and well over half against a big aircraft or one
## that never knew.
##
## The limits: no shot is certain and none is hopeless.
const AIR_PK_MIN := 0.03
const AIR_PK_MAX := 0.85
## Target type (PlatformSpec.air_class). The rating is for the job a missile is bought for, a
## sea-skimmer coming straight in. An agile tactical jet is a little easier than that until it
## manoeuvres; a helicopter and a small drone, slow and unable to break hard but low and small,
## come next; a patrol aircraft, an early-warning aircraft, a tanker, a transport or a bomber is
## a large, steady target.
const AIR_CLASS_FACTOR := {"fighter": 1.1, "rotary": 1.2, "small": 1.15, "large": 1.4}
## Energy. A round has all of it for the first AIR_ENERGY_FULL_SHARE of its reach; after that the
## motor is out and every turn costs speed, down to AIR_ENERGY_AT_REACH of the chance at the limit.
const AIR_ENERGY_FULL_SHARE := 0.5
const AIR_ENERGY_AT_REACH := 0.45
## A target running from the round takes up to AIR_OPENING_LOSS more off what is left at the limit:
## in full when it runs straight down the round's course at AIR_OPENING_PACE of the round's own
## speed or better. A round with its motor still burning overhauls a runner as easily as it meets
## anything else, so a tail chase costs nothing early in the flight; and a helicopter's hundred
## knots does not trouble a missile at any point, where a jet at full power does.
const AIR_OPENING_LOSS := 0.3
const AIR_OPENING_PACE := 0.4
## How much of that loss of energy each kind of target can make the round pay. A round with little
## left cannot follow a fighter's break, but it can still fly into something big and steady, or
## slow.
const AIR_ENERGY_DEMAND := {"fighter": 1.0, "rotary": 0.6, "small": 0.6, "large": 0.5}
## Defensive aids (PlatformSpec.defensive_aids_rating): the share the suite takes off, weighted by
## what the round homes on. A jammer and a towed decoy work on a radar; against a heat seeker only
## the warning and the directed countermeasures count; an imaging seeker sees through most of it.
## The weapon's own resistance to countermeasures divides it. Never more than AIR_AIDS_MOST.
const AIR_AIDS_WEIGHT := {"radar": 1.0, "infrared": 0.5, "imaging": 0.25}
const AIR_AIDS_MOST := 0.5
## Low-altitude clutter. At AIR_CLUTTER_FLOOR_M or lower over the surface, fading out by
## AIR_CLUTTER_CEILING_M, a fire-control radar that guides the round all the way (command,
## semi-active, track-via-missile) is looking along the water at a target and its reflection; a
## round's own small radar seeker looks down into the same clutter from closer and loses less. A
## heat seeker loses nothing.
const AIR_CLUTTER_FLOOR_M := 100.0
const AIR_CLUTTER_CEILING_M := 300.0
const AIR_CLUTTER_ILLUMINATED := 0.8
const AIR_CLUTTER_ACTIVE_SEEKER := 0.9
## A target moving no faster than AIR_CLUTTER_SLOW_KN down there has almost no speed of its own to
## tell it from the sea by: a helicopter in the hover or creeping away, a small drone. This much
## more against any radar.
const AIR_CLUTTER_SLOW_KN := 200.0
const AIR_CLUTTER_SLOW := 0.7


## The terms of one guided round's chance against an aircraft, and their product clamped, as
## {rating, type, energy, manoeuvre, aids, clutter, pk}. `flown_nm` is how far the round has flown
## (negative: not known, no loss of energy); `round_heading_deg` is the course it arrives on (NAN:
## not known, so no tail-chase loss, and the manoeuvre is measured against the aircraft's own
## evasion course). A close-in burst (ciws) is not a missile: only the target and its manoeuvre
## count against it.
static func air_hit_terms(spec: WeaponSpec, target: Unit, flown_nm := -1.0, round_heading_deg := NAN) -> Dictionary:
	var terms := {"rating": spec.base_pk, "type": 1.0, "energy": 1.0, "manoeuvre": 1.0, "aids": 1.0, "clutter": 1.0}
	var missile := spec.type != "ciws"
	# Target type: how hard this kind of airframe is to hit when it does nothing.
	terms["type"] = float(AIR_CLASS_FACTOR.get(target.spec.air_class(), 1.0))
	# Energy: the share of its reach the round has used, and whether it is chasing a target that
	# is running from it.
	if missile and flown_nm >= 0.0 and spec.max_range_nm > 0.0:
		var share := clampf(flown_nm / spec.max_range_nm, 0.0, 1.0)
		var at_reach := AIR_ENERGY_AT_REACH
		if not is_nan(round_heading_deg) and spec.speed_kn > 0.0:
			var down_course := cos(deg_to_rad(Geo.heading_delta(round_heading_deg, target.heading_deg)))
			var pace := clampf(target.speed_kn / (spec.speed_kn * AIR_OPENING_PACE), 0.0, 1.0)
			at_reach *= 1.0 - AIR_OPENING_LOSS * clampf(down_course, 0.0, 1.0) * pace
		var lost := 1.0 - lerpf(1.0, at_reach, clampf((share - AIR_ENERGY_FULL_SHARE) / (1.0 - AIR_ENERGY_FULL_SHARE), 0.0, 1.0))
		terms["energy"] = 1.0 - lost * float(AIR_ENERGY_DEMAND.get(target.spec.air_class(), 1.0))
	# Defensive manoeuvre: the break the aircraft is flying, measured against where the round is
	# coming from (it arrives from astern of its own course).
	terms["manoeuvre"] = DefensiveResponse.evasion_factor(target, spec, NAN if is_nan(round_heading_deg) else round_heading_deg + 180.0)
	# Defensive aids: the jammer, the towed decoy and the warning that cues them.
	if missile:
		var band := "imaging" if spec.guidance.contains("imaging") else spec.seeker_band()
		var taken := target.spec.defensive_aids_rating() * float(AIR_AIDS_WEIGHT.get(band, 0.0)) / maxf(spec.soft_kill_resistance, 0.1)
		terms["aids"] = 1.0 - clampf(taken, 0.0, AIR_AIDS_MOST)
	# Low-altitude clutter: a radar looking along or down at the surface.
	if missile and spec.seeker_band() == "radar":
		var ground := 0.0 if Terrain.is_empty() else maxf(Terrain.elevation_at(target.position), 0.0)
		var low := 1.0 - clampf((target.altitude_m - ground - AIR_CLUTTER_FLOOR_M) / (AIR_CLUTTER_CEILING_M - AIR_CLUTTER_FLOOR_M), 0.0, 1.0)
		var in_clutter := AIR_CLUTTER_ILLUMINATED if spec.requires_radar_support() else AIR_CLUTTER_ACTIVE_SEEKER
		if target.speed_kn <= AIR_CLUTTER_SLOW_KN:
			in_clutter *= AIR_CLUTTER_SLOW
		terms["clutter"] = lerpf(1.0, in_clutter, low)
	var pk := 1.0
	for term: String in terms:
		pk *= float(terms[term])
	terms["pk"] = clampf(pk, AIR_PK_MIN, AIR_PK_MAX)
	return terms


static func air_hit_probability(spec: WeaponSpec, target: Unit, flown_nm := -1.0, round_heading_deg := NAN) -> float:
	return float(air_hit_terms(spec, target, flown_nm, round_heading_deg)["pk"])


## Hit probability once the seeker has acquired a real unit. `range_nm` is how far the round flew
## to get there, where the caller knows it: gunfire depends on it, and so does a missile at an
## aircraft, with the course it arrives on (`round_heading_deg`; air_hit_terms). `running_from` is
## for a torpedo: the target's side has heard it and the target is running from it (WeaponManager).
static func hit_probability(spec: WeaponSpec, target: Unit, range_nm := -1.0, running_from := false, round_heading_deg := NAN) -> float:
	if spec.is_gun():
		var gun_size := clampf(0.75 + target.spec.signature_factor * 0.25, 0.6, 1.1)
		return clampf(spec.base_pk * gun_size * gun_accuracy_factor(spec, target, range_nm), 0.0, 0.99)
	if spec.is_torpedo():
		# A ship that has heard the torpedo and is running gives the weapon a much harder problem.
		# Turning away and opening the range is the only hard answer a surface ship has. Speed on
		# some other course, toward the fish or across it, or with nobody aboard aware of it, buys
		# nothing.
		var evasion := clampf(target.speed_kn / maxf(target.spec.max_speed_kn, 1.0), 0.0, 1.0) if running_from else 0.0
		return clampf(spec.base_pk * (1.0 - TORPEDO_EVASION_BENEFIT * evasion), 0.05, 0.99)
	if target.in_flight():
		return air_hit_probability(spec, target, range_nm, round_heading_deg)
	var size_mod := clampf(0.75 + target.spec.signature_factor * 0.25, 0.6, 1.1)
	return clampf(spec.base_pk * size_mod * DefensiveResponse.evasion_factor(target, spec), 0.0, 0.99)


## How long this weapon would take to cover a given range.
static func time_of_flight_s(spec: WeaponSpec, range_nm: float) -> float:
	if spec.speed_kn <= 0.0:
		return INF
	return range_nm / spec.speed_kn * 3600.0


## Whether this weapon is the right kind for what the track is believed to be. A contact whose
## domain is not yet known cannot be matched to a weapon, which is another reason to classify
## before shooting.
static func suits_track(spec: WeaponSpec, track: Track) -> bool:
	if spec.is_anti_radiation():
		# Only something heard transmitting, on the sea or ashore. An intercept not yet classified
		# has no domain; the missile is the one weapon that does not need to know.
		return track.radiating() and (track.domain == "" or (track.domain in ["surface", "land"] and spec.target_types.has(track.domain)))
	if track.domain == "subsurface":
		return spec.target_types.has("subsurface")
	if track.domain == "surface":
		return spec.target_types.has("surface")
	if track.domain == "air":
		return spec.target_types.has("air")
	if track.domain == "land":
		return spec.target_types.has("land")  # land-attack cruise missiles and gunfire
	return false
