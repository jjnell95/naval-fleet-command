class_name Detection
## Sensor geometry. Pure static functions; no randomness here.
##
## Radar: surface detection is capped by the radar horizon, ~2.23 * (sqrt(h1_m) + sqrt(h2_m)) nm,
## the standard 1.23 * sqrt(h_ft) 4/3-earth approximation converted to metres.
##
## Sonar: an entirely separate channel. Radiated noise rises steeply with speed and jumps again
## when a screw cavitates, which happens sooner in shallow water. Passive range scales with the
## square root of that noise, and is degraded by the listener's own speed. All acoustic constants
## here are GAMEPLAY_ESTIMATE tuning values, not claims about any real platform.

const HORIZON_K := 2.23
const BASELINE_TARGET_HEIGHT_M := 25.0

const NOISE_AT_REST := 0.30  # fraction of full radiated noise when barely moving
const NOISE_SPEED_GAIN := 2.70  # added quadratically up to full speed
const CAVITATION_MULTIPLIER := 2.5
const CAVITATION_SHALLOW_FRACTION := 0.35  # speed fraction where a shallow boat starts cavitating
const CAVITATION_DEEP_FRACTION := 0.75
const CAVITATION_DEPTH_M := 200.0  # depth at which the deep threshold applies
const SELF_NOISE_EXPONENT := 1.5
const PING_INTERCEPT_GAIN := 1.8
const RADAR_PERISCOPE_SIGNATURE := 0.05  # a raised mast is a very small radar target

## Environment. Sea state is the one weather variable that touches every sensor at once: a rough
## sea is loud, which shortens passive sonar, and it throws back clutter that hides small and
## low-flying radar targets. All coefficients are GAMEPLAY_ESTIMATE.
const SEA_STATE_NAMES := ["calm", "smooth", "slight", "moderate", "rough", "very rough", "high"]
const SONAR_LOSS_PER_SEA_STATE := 0.07
const CLUTTER_LOSS_PER_SEA_STATE := 0.05
const SKIMMER_CLUTTER_LOSS_PER_SEA_STATE := 0.06
const SMALL_TARGET_SIGNATURE := 0.5
const SKIMMER_ALTITUDE_M := 60.0
static var sea_state := 0
static var environment: Dictionary = {}
## Daylight, 1.0 with the sun up and 0.0 once it is twelve degrees down (the end of nautical
## twilight). Only the eye cares: radar, sonar and ESM work the same at midnight. Simulation sets it
## from the scenario's clock and position; anything that never sets it fights in daylight.
const NIGHT_SUN_ELEVATION_DEG := -12.0
const NIGHT_VISUAL_FACTOR := 0.35  # GAMEPLAY_ESTIMATE: recognising a hull by eye at night
static var light := 1.0

## Electronic attack. A jammer degrades every hostile radar within its reach, but only against
## targets lying roughly in the jammer's direction: the noise comes down one bearing.
##
## Left alone it covers every hostile radar in reach (barrage). Aimed at one contact, all its power
## goes into that radar: far deeper on the jammer's bearing, a lesser loss all round it, and its
## missile guidance suffers with its search. Every other radar is then clear. GAMEPLAY_ESTIMATE.
const JAM_CONE_DEG := 35.0
const JAM_AIMED_GAIN := 2.5  # times the set's strength, on the jammer's bearing
const JAM_AIMED_ALL_ROUND := 0.5  # and off it
static var jammers: Array = []
static var _jam_batch := false
static var _jam_lobes: Dictionary = {}


static func set_environment(env: Dictionary) -> void:
	environment = env.duplicate()
	sea_state = clampi(int(env.get("sea_state", 0)), 0, SEA_STATE_NAMES.size() - 1)
	light = 1.0


static func set_sun_elevation(elevation_deg: float) -> void:
	light = clampf(1.0 - elevation_deg / NIGHT_SUN_ELEVATION_DEG, 0.0, 1.0)


## Multiplier on how far a lookout can recognise what he is looking at.
## Broken cloud or worse hides what is above its base from a lookout below it, and the other way
## about. The same cover and base the 3D view draws the sky with, and the same defaults.
const CLOUD_HIDES_COVER := 0.6
const DEFAULT_CLOUD_COVER := 0.28
const DEFAULT_CLOUD_BASE_M := 1800.0


static func cloud_between(height_a_m: float, height_b_m: float) -> bool:
	if clampf(float(environment.get("cloud_cover", DEFAULT_CLOUD_COVER)), 0.0, 1.0) < CLOUD_HIDES_COVER:
		return false
	var base := maxf(float(environment.get("cloud_base_m", DEFAULT_CLOUD_BASE_M)), 100.0)
	return (height_a_m >= base) != (height_b_m >= base)


static func visual_light_factor() -> float:
	return lerpf(NIGHT_VISUAL_FACTOR, 1.0, light)


static func light_name() -> String:
	return "day" if light >= 0.999 else ("night" if light <= 0.001 else "twilight")


static func sea_state_name() -> String:
	return SEA_STATE_NAMES[clampi(sea_state, 0, SEA_STATE_NAMES.size() - 1)]


static func sonar_environment_factor() -> float:
	return clampf(1.0 - SONAR_LOSS_PER_SEA_STATE * sea_state, 0.4, 1.0)


## Clutter loss against a surface target: a small craft in a big sea is hard to pick out.
static func clutter_factor(target_signature: float) -> float:
	if target_signature >= SMALL_TARGET_SIGNATURE:
		return 1.0
	return clampf(1.0 - CLUTTER_LOSS_PER_SEA_STATE * sea_state, 0.5, 1.0)


## Clutter loss against a round in flight: a sea-skimmer rides in the wave returns.
static func weapon_clutter_factor(wspec: WeaponSpec, weapon_altitude := -1.0) -> float:
	if (wspec.altitude_m if weapon_altitude < 0.0 else weapon_altitude) > SKIMMER_ALTITUDE_M:
		return 1.0
	return clampf(1.0 - SKIMMER_CLUTTER_LOSS_PER_SEA_STATE * sea_state, 0.5, 1.0)


## Called once per sensor cycle so the per-lookup cost of jamming stays small.
static func refresh_jammers(units: Array) -> void:
	jammers.clear()
	for u: Unit in units:
		if u.jamming():
			jammers.append(u)


## Multiplier on an observer's radar reach toward `target_pos`, 1.0 when unjammed.
static func begin_jamming_batch() -> void:
	_jam_lobes.clear()
	_jam_batch = true


static func end_jamming_batch() -> void:
	_jam_batch = false
	_jam_lobes.clear()


## One lobe for each jammer working on this observer: its bearing, the share of radar reach left
## inside the cone about it, and the share left everywhere else.
static func jamming_lobes(observer: Unit) -> Array[Vector3]:
	var lobes: Array[Vector3] = []
	for j: Unit in jammers:
		if j.faction == observer.faction:
			continue
		var aimed := j.jam_track != null
		if aimed and j.jam_track.truth != observer:
			continue  # all of it is going into some other radar
		var distance := observer.position.distance_to(j.position)
		var bearing := Geo.bearing_deg(observer.position, j.position)
		for sensor: SensorSpec in j.sensors:
			if sensor.kind == "jammer" and sensor.jam_range_nm >= distance:
				if aimed:
					lobes.append(Vector3(bearing, 1.0 / (1.0 + sensor.jam_strength * JAM_AIMED_GAIN), 1.0 / (1.0 + sensor.jam_strength * JAM_AIMED_ALL_ROUND)))
				else:
					lobes.append(Vector3(bearing, 1.0 / (1.0 + sensor.jam_strength), 1.0))
	return lobes


static func jam_penalty(observer: Unit, target_pos: Vector2) -> float:
	if jammers.is_empty():
		return 1.0
	var lobes: Array[Vector3]
	if _jam_batch:
		if not _jam_lobes.has(observer):
			_jam_lobes[observer] = jamming_lobes(observer)
		lobes = _jam_lobes[observer]
	else:
		lobes = jamming_lobes(observer)
	if lobes.is_empty():
		return 1.0  # every jammer is friendly or out of reach: no bearing to take
	var factor := 1.0
	var bearing := Geo.bearing_deg(observer.position, target_pos)
	for lobe: Vector3 in lobes:
		factor = minf(factor, lobe.y if absf(Geo.heading_delta(bearing, lobe.x)) <= JAM_CONE_DEG else lobe.z)
	return factor


## Whether aimed jamming has broken this shooter's radar guidance onto something of this size there.
## Close enough in, the radar burns through and guides again. Barrage noise does not reach this far.
static func guidance_jammed(shooter: Unit, target_pos: Vector2, signature: float) -> bool:
	var aimed := false
	for j: Unit in jammers:
		aimed = aimed or (j.jam_track != null and j.jam_track.truth == shooter)
	if not aimed:
		return false
	var best := 0.0
	for s in shooter.sensors:
		if s.kind == "radar":
			best = maxf(best, s.range_air_nm)
	return shooter.position.distance_to(target_pos) > best * signature * shooter.sensor_efficiency() * jam_penalty(shooter, target_pos)


## Whether a radar's picture toward that point is currently degraded, for the display.
static func is_jammed_toward(observer: Unit, target_pos: Vector2) -> bool:
	return jam_penalty(observer, target_pos) < 0.999


static func radar_horizon_nm(h1_m: float, h2_m: float) -> float:
	return HORIZON_K * (sqrt(maxf(h1_m, 0.0)) + sqrt(maxf(h2_m, 0.0)))


## How high the sensor actually is. For a ship that is its mast; for an aircraft it is however
## high the aircraft is flying, which is why maritime patrol sees so much further than a frigate.
static func observer_height_m(observer: Unit, sensor: SensorSpec) -> float:
	if observer.in_flight():
		return observer.altitude_m
	if observer.spec.domain == "land":
		return Terrain.elevation_at(observer.position) + sensor.antenna_height_m
	return sensor.antenna_height_m


static func radar_range_vs_surface_nm(sensor: SensorSpec, target_signature: float, target_height_m: float, observer_height := -1.0) -> float:
	var height := sensor.antenna_height_m if observer_height < 0.0 else observer_height
	return minf(sensor.range_surface_nm * target_signature, radar_horizon_nm(height, target_height_m))


## Best emitting radar range of an observer against a surface target. 0 if silent or no radar.
static func best_radar_range_nm(observer: Unit, target_signature: float, target_height_m: float) -> float:
	if not observer.radar_on:
		return 0.0
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "radar":
			best = maxf(best, radar_range_vs_surface_nm(s, target_signature, target_height_m, observer_height_m(observer, s)))
	return best * observer.sensor_efficiency()


## Range the observer's radar would have against a baseline target (for range rings), ignoring
## the on/off state.
static func nominal_radar_ring_nm(observer: Unit) -> float:
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "radar":
			best = maxf(best, radar_range_vs_surface_nm(s, 1.0, BASELINE_TARGET_HEIGHT_M, observer_height_m(observer, s)))
	return best


## Radar range against an in-flight weapon. A sea-skimming round hides below the horizon until
## it is close; a high-flying round is seen much further out but is still a small radar target.
static func weapon_detection_range_nm(sensor: SensorSpec, wspec: WeaponSpec, observer_height := -1.0, weapon_altitude := -1.0) -> float:
	var height := sensor.antenna_height_m if observer_height < 0.0 else observer_height
	var by_power := sensor.range_air_nm * wspec.signature_factor
	var by_horizon := radar_horizon_nm(height, wspec.altitude_m if weapon_altitude < 0.0 else weapon_altitude)
	return minf(by_power, by_horizon)


## Best range at which an emitting observer can see a given weapon type. 0 if silent.
static func best_weapon_detection_nm(observer: Unit, wspec: WeaponSpec, weapon_altitude := -1.0) -> float:
	if not observer.radar_on:
		return 0.0
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "radar":
			best = maxf(best, weapon_detection_range_nm(s, wspec, observer_height_m(observer, s), weapon_altitude))
	return best * observer.sensor_efficiency()


## Radar signature actually presented by a unit. A submerged boat presents nothing at all; at
## periscope depth it presents almost nothing.
static func radar_signature_of(target: Unit) -> float:
	if target.is_aircraft():
		return target.spec.signature_factor if target.in_flight() else 0.0
	if target.submerged():
		return 0.0
	if target.at_periscope_depth():
		# A snorkel head and its exhaust plume are a good deal more than a periscope.
		return target.spec.signature_factor * (SubmarinePower.SNORKEL_RADAR_SIGNATURE if SubmarinePower.snorkelling(target) else RADAR_PERISCOPE_SIGNATURE)
	return target.spec.signature_factor


## Radar against something in the air. Altitude buys enormous horizon, so aircraft are seen from
## much further off than ships, limited instead by how small a target they are.
static func radar_air_range_nm(sensor: SensorSpec, target_signature: float, altitude_m: float, observer_height := -1.0) -> float:
	var height := sensor.antenna_height_m if observer_height < 0.0 else observer_height
	return minf(sensor.range_air_nm * target_signature, radar_horizon_nm(height, altitude_m))


static func best_radar_air_range_nm(observer: Unit, target_signature: float, altitude_m: float) -> float:
	if not observer.radar_on:
		return 0.0
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "radar":
			best = maxf(best, radar_air_range_nm(s, target_signature, altitude_m, observer_height_m(observer, s)))
	return best * observer.sensor_efficiency()


## Detection quality in [0,1] (0 = not detected, →1 = very close).
static func radar_quality(observer: Unit, target: Unit) -> float:
	var signature := radar_signature_of(target)
	if signature <= 0.0:
		return 0.0
	var r := best_radar_air_range_nm(observer, signature, target.altitude_m) if target.in_flight() \
		else best_radar_range_nm(observer, signature, mast_or_altitude_m(target)) * clutter_factor(signature)
	r *= jam_penalty(observer, target.position)
	if r <= 0.0:
		return 0.0
	var d := observer.position.distance_to(target.position)
	if d > r:
		return 0.0
	if terrain_masks(observer, target):
		return 0.0  # in range, but there is a hill in the way
	return clampf(1.0 - d / r, 0.0, 1.0)


## Which of the observer's radars gives the reach `radar_quality` used against this target: the
## set the plot is credited to. Null when it has no radar that reaches at all.
static func radar_sensor_for(observer: Unit, target: Unit) -> SensorSpec:
	var signature := radar_signature_of(target)
	var best := 0.0
	var best_sensor: SensorSpec = null
	for s in observer.sensors:
		if s.kind != "radar":
			continue
		var height := observer_height_m(observer, s)
		var r := radar_air_range_nm(s, signature, target.altitude_m, height) if target.in_flight() \
			else radar_range_vs_surface_nm(s, signature, mast_or_altitude_m(target), height)
		if r > best:
			best = r
			best_sensor = s
	return best_sensor


## Best classification rate among the observer's emitting radars.
static func classify_rate(observer: Unit) -> float:
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "radar":
			best = maxf(best, s.classify_rate)
	return best


# --- Acoustics ---------------------------------------------------------------------------

## Speed at which this unit begins to cavitate, as a fraction of its maximum. Deeper is quieter.
static func cavitation_fraction(u: Unit) -> float:
	var depth_ratio := clampf(u.depth_m / CAVITATION_DEPTH_M, 0.0, 1.0)
	return lerpf(CAVITATION_SHALLOW_FRACTION, CAVITATION_DEEP_FRACTION, depth_ratio)


## Radiated noise, relative to a noisy surface combatant at full speed being 1.0-ish.
static func acoustic_noise(u: Unit) -> float:
	var frac := clampf(u.speed_kn / maxf(u.spec.max_speed_kn, 1.0), 0.0, 1.0)
	var noise := u.spec.acoustic_signature * (NOISE_AT_REST + NOISE_SPEED_GAIN * frac * frac)
	if frac > cavitation_fraction(u):
		noise *= CAVITATION_MULTIPLIER
	if SubmarinePower.on_diesels(u):
		noise *= SubmarinePower.DIESEL_NOISE  # the one time a conventional boat is not quiet
	return noise


static func is_cavitating(u: Unit) -> bool:
	var frac := clampf(u.speed_kn / maxf(u.spec.max_speed_kn, 1.0), 0.0, 1.0)
	return frac > cavitation_fraction(u)


## How well a listener hears anything at all while making its own noise. Slowing down to listen
## is one of the few levers a submarine commander has, so it matters.
static func self_noise_factor(observer: Unit, sensor: SensorSpec) -> float:
	var frac := clampf(observer.speed_kn / maxf(observer.spec.max_speed_kn, 1.0), 0.0, 1.0)
	var penalty := pow(frac, SELF_NOISE_EXPONENT) * (1.0 - sensor.self_noise_tolerance)
	return clampf(1.0 - penalty, 0.15, 1.0)


## Display queries use peek all the way down to the bottom sample, including array readiness.
static func sonar_sensor_ready(observer: Unit, sensor: SensorSpec, peek := false) -> bool:
	return (not sensor.requires_hover or DippingSonar.listening(observer)) and TowedArray.sensor_ready(observer, sensor, peek)


## The baffles. A sonar fixed to the hull is deaf in the arc astern, where the hull itself and the
## screws lie between it and the sound: nothing there is heard and no ping comes back from it. An
## array streamed on a cable (a towed or variable-depth set) is clear of the hull, and a dipping
## set hangs under a hovering helicopter; neither has the arc. It is why a boat turns to clear
## its baffles, and why astern is the way to come at one. GAMEPLAY_ESTIMATE half-angle.
const BAFFLE_HALF_ANGLE_DEG := 30.0


static func has_baffles(observer: Unit, sensor: SensorSpec) -> bool:
	if sensor.kind != "sonar" or sensor.requires_hover or sensor.array_depth_m > 0.0:
		return false
	return observer.needs_sea_room()


## Whether every sonar this unit can listen on right now is a hull set: it then has no ears astern
## at all, which is what the chart's gap in the sonar ring shows.
static func deaf_astern(u: Unit) -> bool:
	var any := false
	for s in u.sensors:
		if s.kind != "sonar" or not sonar_sensor_ready(u, s, true):
			continue
		if not has_baffles(u, s):
			return false
		any = true
	return any


static func baffled(observer: Unit, sensor: SensorSpec, at: Vector2) -> bool:
	if not has_baffles(observer, sensor):
		return false
	return absf(Geo.heading_delta(observer.heading_deg + 180.0, Geo.bearing_deg(observer.position, at))) <= BAFFLE_HALF_ANGLE_DEG


## Range at which `observer` can hear `target` on this array. Zero if it cannot. With `with_path`
## false it leaves out what the water column does (layer, shallow floor), which is the direct-path
## figure a convergence-zone check starts from.
static func passive_sonar_range_nm(observer: Unit, sensor: SensorSpec, target: Unit, with_path := true) -> float:
	if sensor.passive_sensitivity_nm <= 0.0 or target.is_aircraft() or target.spec.domain == "land":
		return 0.0
	if baffled(observer, sensor, target.position):
		return 0.0
	if not sonar_sensor_ready(observer, sensor):
		return 0.0  # a dipping set has to be in the water
	var noise := acoustic_noise(target)
	if noise <= 0.0:
		return 0.0
	var r := sensor.passive_sensitivity_nm * sqrt(noise) * self_noise_factor(observer, sensor) * observer.sensor_efficiency() * sonar_environment_factor()
	return r * Acoustics.passive_path_factor(observer, sensor, target) if with_path else r


## Best passive range across the observer's arrays, with the sensor that achieved it.
static func best_passive_sonar(observer: Unit, target: Unit) -> Dictionary:
	var best_range := 0.0
	var best_sensor: SensorSpec = null
	for s in observer.sensors:
		if s.kind != "sonar":
			continue
		var r := passive_sonar_range_nm(observer, s, target)
		if r > best_range:
			best_range = r
			best_sensor = s
	return {"range_nm": best_range, "sensor": best_sensor}


## Active sonar reach. Firm range and bearing, at the cost of telling everyone where you are.
static func best_active_sonar_nm(observer: Unit, peek := false) -> float:
	if not observer.active_sonar_emitting(peek):
		return 0.0
	var best := 0.0
	for s in observer.sensors:
		if s.kind != "sonar":
			continue
		if not sonar_sensor_ready(observer, s, peek):
			continue
		best = maxf(best, s.active_range_nm)
	return best * observer.sensor_efficiency()


## Active reach against one particular target, after the layer and the floor have had their say.
static func active_sonar_reach_nm(observer: Unit, target: Unit) -> float:
	if not observer.active_sonar_emitting():
		return 0.0
	var best := 0.0
	for s in observer.sensors:
		if s.kind != "sonar" or s.active_range_nm <= 0.0:
			continue
		if not sonar_sensor_ready(observer, s) or baffled(observer, s, target.position):
			continue
		best = maxf(best, s.active_range_nm * Acoustics.active_path_factor(observer, s, target))
	return best * observer.sensor_efficiency()


## Which set gives `active_sonar_reach_nm` its figure against this target. Null if none reaches.
static func active_sonar_sensor_for(observer: Unit, target: Unit) -> SensorSpec:
	var best := 0.0
	var best_sensor: SensorSpec = null
	for s in observer.sensors:
		if s.kind != "sonar" or s.active_range_nm <= 0.0:
			continue
		if not sonar_sensor_ready(observer, s) or baffled(observer, s, target.position):
			continue
		var r := s.active_range_nm * Acoustics.active_path_factor(observer, s, target)
		if r > best:
			best = r
			best_sensor = s
	return best_sensor


## Nominal passive reach against a baseline noisy surface ship, for drawing sensor rings.
static func nominal_passive_ring_nm(observer: Unit) -> float:
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "sonar" and s.passive_sensitivity_nm > 0.0:
			if not sonar_sensor_ready(observer, s, true):
				continue
			best = maxf(best, s.passive_sensitivity_nm * self_noise_factor(observer, s))
	return best


## An active transmitter is itself a loud noise in the water, heard well beyond its own reach.
static func active_sonar_detection_nm(listener: Unit, emitter: Unit) -> float:
	return ping_reach_nm(listener, ping_receiver(listener, emitter))


## Which array heard the transmission. A helicopter has no machinery noise in the water
## to select a set by, and a ship's machinery and ping need not carry to the same set.
static func ping_receiver(listener: Unit, emitter: Unit) -> SensorSpec:
	if not emitter.active_sonar_emitting():
		return null
	var best := 0.0
	var receiver: SensorSpec
	for s in listener.sensors:
		if s.kind == "sonar" and s.passive_sensitivity_nm > 0.0:
			if not sonar_sensor_ready(listener, s) or baffled(listener, s, emitter.position):
				continue  # a dipping set hears nothing until it is in the water; a hull set nothing astern
			var gain := s.passive_sensitivity_nm * PING_INTERCEPT_GAIN * self_noise_factor(listener, s)
			if gain > best:
				receiver = s
				best = gain
	return receiver


static func ping_reach_nm(listener: Unit, receiver: SensorSpec) -> float:
	if receiver == null:
		return 0.0
	# The same sea and the same damaged arrays as any other sound the listener works with.
	return receiver.passive_sensitivity_nm * PING_INTERCEPT_GAIN * self_noise_factor(listener, receiver) * sonar_environment_factor() * listener.sensor_efficiency()


## Best classification rate among the observer's sonars.
static func sonar_classify_rate(observer: Unit) -> float:
	var best := 0.0
	for s in observer.sensors:
		if s.kind == "sonar" and sonar_sensor_ready(observer, s):
			best = maxf(best, s.classify_rate)
	return best


## A running torpedo is loud. This is how a ship gets any warning at all of one.
static func torpedo_detection_nm(listener: Unit, wspec: WeaponSpec) -> float:
	var best := 0.0
	for s in listener.sensors:
		if s.kind == "sonar" and s.passive_sensitivity_nm > 0.0:
			if not sonar_sensor_ready(listener, s):
				continue
			best = maxf(best, s.passive_sensitivity_nm * sqrt(maxf(wspec.acoustic_signature, 0.01)) * self_noise_factor(listener, s))
	return best * sonar_environment_factor() * listener.sensor_efficiency()


# --- Electronic support -------------------------------------------------------------------

## How high the emitter's antenna is, for the line-of-sight limit on hearing it.
static func emitter_height_m(emitter: Unit) -> float:
	if emitter.in_flight():
		return emitter.altitude_m
	var best := 0.0
	for s in emitter.sensors:
		if s.kind == "radar":
			best = maxf(best, s.antenna_height_m)
	if emitter.spec.domain == "land":
		best += Terrain.elevation_at(emitter.position)
	return maxf(best, 5.0)


## The strongest radar the emitter is actually transmitting on, as a power proxy.
static func emitted_radar_power(emitter: Unit) -> float:
	var best := 0.0
	if emitter.radar_emitting():
		for s in emitter.sensors:
			if s.kind == "radar":
				# Air-search sets are not weak emitters merely because their surface detection
				# figure is horizon-limited. An airborne warning receiver hears that energy.
				best = maxf(best, maxf(s.range_surface_nm, s.range_air_nm))
	if emitter.jamming():
		for s in emitter.sensors:
			if s.kind == "jammer":
				best = maxf(best, s.jam_range_nm)  # a jammer is the loudest thing on the air
	return best


## Range at which this ESM set hears that emitter. Line of sight still applies, but nothing about
## how small the emitter is does: a stealthy ship that switches on is as loud as any other.
static func esm_detection_nm(listener: Unit, sensor: SensorSpec, emitter: Unit) -> float:
	if sensor.kind != "esm":
		return 0.0
	var power := emitted_radar_power(emitter)
	if power <= 0.0:
		return 0.0
	var horizon := radar_horizon_nm(observer_height_m(listener, sensor), emitter_height_m(emitter))
	return minf(power * sensor.esm_gain, horizon)


## Best ESM reach across the listener's sets, with the set that achieved it.
static func best_esm(listener: Unit, emitter: Unit) -> Dictionary:
	var best_range := 0.0
	var best_sensor: SensorSpec = null
	for s in listener.sensors:
		if s.kind != "esm":
			continue
		var r := esm_detection_nm(listener, s, emitter) * listener.sensor_efficiency()
		if r > best_range:
			best_range = r
			best_sensor = s
	return {"range_nm": best_range, "sensor": best_sensor}


## Nominal ESM reach against a ship radiating a typical search radar, for drawing a ring.
static func nominal_esm_ring_nm(listener: Unit) -> float:
	var best := 0.0
	for s in listener.sensors:
		if s.kind == "esm":
			best = maxf(best, nominal_esm_range_nm(listener, s))
	return best


## One set's nominal reach against a ship radiating a typical search radar: what an operator
## assumes of an intercept before anything says how far off, or how high, the emitter is.
static func nominal_esm_range_nm(listener: Unit, sensor: SensorSpec) -> float:
	return minf(30.0 * sensor.esm_gain, radar_horizon_nm(observer_height_m(listener, sensor), BASELINE_TARGET_HEIGHT_M))


# --- Terrain ------------------------------------------------------------------------------

## How high something stands above the sea, for terrain masking: an aircraft's altitude, nothing
## at all for a submerged boat, otherwise the masthead. The same number serves for both ends of a
## path, because a ship's antennas sit on the mast it is measured by.
static func mast_or_altitude_m(u: Unit) -> float:
	if u.in_flight():
		return u.altitude_m
	if u.submerged():
		return 0.0
	if u.spec.domain == "land":
		# An installation stands on its ground: a radar on a headland sees over the water from
		# the headland's height, and is seen from that height too.
		return Terrain.elevation_at(u.position) + maxf(u.spec.mast_height_m, 1.0)
	return maxf(u.spec.mast_height_m, 1.0)


## True when the ground between two units blocks a radar or ESM path. This is what makes a
## corvette in the lee of an island disappear while the aircraft above it stays in view.
static func terrain_masks(observer: Unit, target: Unit) -> bool:
	if Terrain.is_empty():
		return false
	return Terrain.masks_line_of_sight(observer.position, mast_or_altitude_m(observer), target.position, mast_or_altitude_m(target))


## True when land lies between two units on an acoustic path. Sound does not climb a hill, so
## depth and altitude are irrelevant here: either the water is continuous or it is not.
static func acoustic_path_blocked(observer: Unit, target: Unit) -> bool:
	if Terrain.is_empty():
		return false
	return Terrain.blocks_path(observer.position, target.position)


## Whether the ground hides a round in flight. A torpedo is an acoustic path; anything above the
## water is a sight line flown at the round's own cruise altitude, which is why a sea-skimmer
## vanishes behind a headland and a round at 8000 m does not.
static func terrain_hides_weapon(observer: Unit, w: Weapon) -> bool:
	if Terrain.is_empty():
		return false
	if w.spec.is_torpedo():
		return Terrain.blocks_path(observer.position, w.position)
	return Terrain.masks_line_of_sight(observer.position, mast_or_altitude_m(observer), w.position, w.flight_altitude_m())


# --- What a hit or a loss can be noticed by ----------------------------------------------

## How far off a lookout can make out an explosion, a fire or a ship going down on a clear day: well
## past where he could say what she is. GAMEPLAY_ESTIMATE.
const EFFECT_SIGHTING_NM := 12.0
## How close he has to come to find wreckage afterwards, and the oil and debris that come up from a
## boat, once they have had time to. GAMEPLAY_ESTIMATE.
const WRECKAGE_SIGHTING_NM := 4.0
const DEBRIS_SIGHTING_NM := 2.0
const DEBRIS_RISES_S := 60.0
## How far a sonar carries an underwater explosion, and a hull breaking up on its way down, in still
## water. Both are far louder than any ship under way. GAMEPLAY_ESTIMATE.
const EXPLOSION_HEARD_NM := 20.0
const BREAKING_UP_HEARD_NM := 15.0
## Smoke, flame or a list that shows from outside the ship, and what looks like a wreck of one.
## Fractions of Unit.fire and Unit.flooding. GAMEPLAY_ESTIMATE.
const SMOKE_SHOWS := 0.08
const LIST_SHOWS := 0.2
const FIRE_HEAVY := 0.5
const LIST_HEAVY := 0.5


## What one observer makes of an effect (TrackManager.pending_effects), as {state, source, confidence,
## note}, or {} for nothing. The same rule for every side. `fresh` is whether it is happening now;
## after that only wreckage is left. `on_radar` is whether the observer itself held the unit on its
## radar at the time. A radar shows nothing of a hit on a ship: only a return that has gone.
static func effect_evidence(observer: Unit, effect: Dictionary, fresh: bool, on_radar: bool, now: float) -> Dictionary:
	var sunk: bool = effect["kind"] == "sunk"
	if effect_seen(observer, effect, fresh, now):
		var note := "hit seen"
		if sunk:
			note = ("seen to fall" if effect["airborne"] else "seen to go down" if effect["domain"] != "land" else "seen destroyed") if fresh else "wreckage found"
		return {"state": "destroyed" if sunk else "hit", "source": "lookout", "confidence": "high", "note": note}
	if not fresh:
		return {}
	if sunk and on_radar and observer.radar_emitting():
		if effect["airborne"]:
			return {"state": "destroyed", "source": "radar", "confidence": "high", "note": "fell on radar"}
		return {"state": "probable_loss", "source": "radar", "confidence": "medium", "note": "radar contact gone"}
	var ready := false
	for s in observer.sensors:
		if s.kind == "sonar" and s.passive_sensitivity_nm > 0.0 and sonar_sensor_ready(observer, s, true):
			ready = true
			break
	return heard_effect(observer.position, effect) if ready else {}


## What a listener at `from`, a ship's sonar or a buoy, hears of an effect as it happens.
static func heard_effect(from: Vector2, effect: Dictionary) -> Dictionary:
	if effect["airborne"] or effect["domain"] == "land":
		return {}
	var sunk: bool = effect["kind"] == "sunk"
	if not sunk and not effect["underwater"]:
		return {}
	var at: Vector2 = effect["position"]
	if from.distance_to(at) > (BREAKING_UP_HEARD_NM if sunk else EXPLOSION_HEARD_NM) * sonar_environment_factor():
		return {}
	if not Terrain.is_empty() and Terrain.blocks_path(from, at):
		return {}
	if sunk:
		return {"state": "probable_loss", "source": "sonar", "confidence": "medium", "note": "breaking-up noises"}
	return {"state": "possible", "source": "sonar", "confidence": "medium", "note": "underwater explosion"}


## Whether a lookout aboard `observer` can see an effect, or what is left of it.
static func effect_seen(observer: Unit, effect: Dictionary, fresh: bool, now: float) -> bool:
	if observer.submerged():
		return false
	var limit := EFFECT_SIGHTING_NM
	var height := float(effect["height_m"])
	if effect["submerged"]:
		if effect["kind"] != "sunk" or now - float(effect["time"]) < DEBRIS_RISES_S:
			return false
		limit = DEBRIS_SIGHTING_NM
		height = 1.0
	elif not fresh:
		if effect["kind"] != "sunk" or effect["airborne"]:
			return false
		limit = WRECKAGE_SIGHTING_NM
	return sight_line(observer, effect["position"], height, limit)


## Whether somebody aboard can see something at a place, `limit_nm` off at most in clear daylight:
## the light, the weather, the horizon, the cloud and the ground all have their say.
static func sight_line(observer: Unit, at: Vector2, height_m: float, limit_nm: float) -> bool:
	var d := observer.position.distance_to(at)
	if d > minf(limit_nm * visual_light_factor(), float(environment.get("visibility_nm", 12.0))):
		return false
	var own_height := mast_or_altitude_m(observer)
	if d > radar_horizon_nm(own_height, height_m) or cloud_between(own_height, height_m):
		return false
	return Terrain.is_empty() or not Terrain.masks_line_of_sight(observer.position, own_height, at, height_m)


## The state a lookout can put into words for a ship or a site: "", "smoke" or "heavy". Never asked of
## an aircraft or a boat, and never the condition itself.
static func visible_damage(u: Unit) -> String:
	if u.is_aircraft() or u.is_submarine():
		return ""
	if u.fire >= FIRE_HEAVY or u.flooding >= LIST_HEAVY:
		return "heavy"
	return "smoke" if u.fire >= SMOKE_SHOWS or u.flooding >= LIST_SHOWS else ""
