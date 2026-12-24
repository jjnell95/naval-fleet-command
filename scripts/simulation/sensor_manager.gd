class_name SensorManager
extends Node
## Runs sensor cycles at SENSOR_DT and feeds observations to the TrackManager.
## Every faction is processed the same way: the AI reads the same track picture the player does.
##
## Two independent channels. Radar gives a firm plot but cannot see under water and announces the
## sender. Sonar hears everything that makes noise, but passively it gives a bearing and only a
## guess at range until the listener has manoeuvred enough to work up a solution.
##
## In play a cycle is spread over the ticks of its second: each tick takes a share of the
## observers, and the last also files the buoys, ages the plots and finds the rounds in flight, so
## no one tick carries the whole cycle. The shares are dealt at the start of each cycle to even out
## the work, by how many reports each observer filed in its last look: a few observers (an
## airborne radar, a ship hearing a whole raid) can file most of a cycle's reports. Every report
## in a cycle is filed as part of the cycle that began at its first slice (TrackManager.cycle_at),
## so a contact several observers hold is merged once a cycle, as when they all looked at once.
## run_cycle runs a whole cycle in one go, as tests and the measuring tools want it.

const SENSOR_DT := 1.0
const SLICES := 4
const SLICE_DT := SENSOR_DT / SLICES
const OBS_SIGMA_BASE_NM := 0.05  # GAMEPLAY: radar plot error
const OBS_SIGMA_PER_NM := 0.003
const ACTIVE_SONAR_SIGMA_NM := 0.12
const INITIAL_RANGE_FRACTION := 0.55  # what an operator assumes before working the problem
## How far past the reach it was heard at a contact's worked-out range may lie before the solution
## is thrown out as impossible.
const REACH_MARGIN := 1.5
const ESM_CLASSIFY_BONUS := 2.2  # a radar type is a fingerprint
const CZ_BEARING_PENALTY := 1.5  # a zone bearing is blurred by the long refracted path
const CZ_QUALITY := 0.25
const CZ_CLASSIFY_FACTOR := 0.5
## An emitter at height is heard far past the nominal line: a crossed fix out to here is believed.
const ESM_SOLUTION_LIMIT_NM := 400.0

var unit_manager: UnitManager
var track_manager: TrackManager
var threat_manager: ThreatManager
var weapon_manager: WeaponManager
var aviation_manager: AviationManager
var rng := RandomNumberGenerator.new()
## Time towards the next slice. An engagement starts three slices short, so its first slice runs a
## second in, where its first whole cycle did: the first look at anything comes when it always has.
var _accum := SLICE_DT - SENSOR_DT
## The slice of the cycle that runs next, and when the cycle it belongs to began.
var _slice := 0
var _cycle_at := 0.0
## The cycle's observers by slice (unit indices, in unit order), and the reports each observer
## filed in its last look (unit index -> count), which the next cycle is dealt by.
var _plan: Array = []
var _work: Dictionary = {}
## What an observer's passes cost before it files anything, counted as reports.
const OBSERVER_WORK := 8
## A cycle with less work than this runs whole in its first slice: each slice works out every
## unit's figures afresh, which costs more than spreading a small cycle saves.
const SPREAD_MIN_WORK := 200
## What the units on the roster are and carry, read from their specs and fitted sets, never the
## battle: kept until the roster changes, so a slice does not ask every unit again what it is.
var _fits: RosterFits = null
## Development switch: run the original pair-by-pair passes (REFERENCE_PASSES) instead of the
## ones that work out each unit's figures once per cycle. Both make the same reports in the same
## order with the same random draws, so the tracks come out identical (tests/test_sensor_cycle.gd
## checks it), and tools/measure_sensor_cycle.gd times one against the other. Never set in play:
## the reference is a development tool and is not exported with the game.
var reference_path := false
const REFERENCE_PASSES := "res://tools/measure_sensor_cycle_reference.gd"
## Work counters for tests and the measuring tools: sonar pairs the acoustic model was run for, and
## pairs close enough for a lookout to weigh. Never read in play.
var sonar_pairs_weighed := 0
var lookout_pairs_weighed := 0


## Keep each platform's sets in installation order. A ship or submarine
## carries them at a fixed height. An aircraft can share its previous ranges
## only at the same altitude. Read a land site's elevation on each look.
class Antennas:
	var altitude_m := 0.0
	var radars: Array[SensorSpec] = []
	var air_reach := PackedFloat64Array()
	var surface_reach := PackedFloat64Array()
	var radar_roots := PackedFloat64Array()
	var highest_radar := 0.0
	var classify_rate := 0.0
	var receivers: Array[SensorSpec] = []
	var gains := PackedFloat64Array()
	var esm_roots := PackedFloat64Array()
	var highest_esm := 0.0
	var lines := PackedFloat64Array()

	func _init(u: Unit) -> void:
		altitude_m = u.altitude_m
		for s in u.sensors:
			if s.kind == "radar":
				var height := Detection.observer_height_m(u, s)
				# Radar uses the set's own antenna for a negative height.
				var root := sqrt(maxf(height if height >= 0.0 else s.antenna_height_m, 0.0))
				radars.append(s)
				air_reach.append(s.range_air_nm)
				surface_reach.append(s.range_surface_nm)
				radar_roots.append(root)
				highest_radar = maxf(highest_radar, root)
				classify_rate = maxf(classify_rate, s.classify_rate)
			elif s.kind == "esm":
				var root := sqrt(maxf(Detection.observer_height_m(u, s), 0.0))
				receivers.append(s)
				gains.append(s.esm_gain)
				esm_roots.append(root)
				highest_esm = maxf(highest_esm, root)
				lines.append(Detection.nominal_esm_range_nm(u, s))


## What never changes about a unit once it is on the roster, by roster index: whether it is an
## aircraft or a shore site, the sets it carries and the heights and signature its spec gives it.
## The roster only ever grows, and a unit's spec and sets are fixed when it is loaded, so this is
## built again only when the roster's size or last unit differs from what it was built from.
class RosterFits:
	extends RefCounted
	var size := -1
	var last: Unit = null
	var air := PackedByteArray()  # Unit.is_aircraft
	var land := PackedByteArray()  # spec.domain is "land"
	var radar := PackedByteArray()  # Unit.has_radar
	var mast := PackedFloat64Array()  # maxf(spec.mast_height_m, 1.0), Detection.mast_or_altitude_m afloat
	var antenna := PackedFloat64Array()  # the tallest radar antenna, from 0: Detection.emitter_height_m's start
	var signature := PackedFloat64Array()  # spec.signature_factor
	var antenna_sets: Array[Antennas] = []
	## The units fitted with a jammer, the only ones Detection.refresh_jammers can find jamming.
	var jammers: Array[Unit] = []

	func _init(list: Array[Unit]) -> void:
		size = list.size()
		last = null if list.is_empty() else list[-1]
		air.resize(size)
		land.resize(size)
		radar.resize(size)
		mast.resize(size)
		antenna.resize(size)
		signature.resize(size)
		antenna_sets.resize(size)
		for i in size:
			var u := list[i]
			air[i] = 1 if u.is_aircraft() else 0
			land[i] = 1 if u.spec.domain == "land" else 0
			radar[i] = 1 if u.has_radar() else 0
			mast[i] = maxf(u.spec.mast_height_m, 1.0)
			signature[i] = u.spec.signature_factor
			var best := 0.0
			for s in u.sensors:
				if s.kind == "radar":
					best = maxf(best, s.antenna_height_m)
			antenna[i] = best
			if air[i] == 0 and land[i] == 0:
				antenna_sets[i] = Antennas.new(u)
			if u.has_jammer():
				jammers.append(u)

	func matches(list: Array[Unit]) -> bool:
		return size == list.size() and (list.is_empty() or list[-1] == last)

	## Unit.is_engageable, with the unit's kind read from here.
	func engageable(u: Unit, i: int) -> bool:
		return u.alive and (air[i] == 0 or u.flight_state == Unit.FlightState.AIRBORNE or u.flight_state == Unit.FlightState.RECOVERING)


## What every unit presents to the radar and ESM passes this cycle, worked out once instead of once
## per observer-target pair. Nothing moves, switches a set or takes damage inside a sensor cycle,
## so each figure is exactly what the Detection function it replaces returns for that pair.
class CycleFacts:
	extends RefCounted
	var units: Array[Unit] = []
	var others: Dictionary[String, OrderedPointBlocks] = {}  # faction -> engageable units of every other side, in unit order
	var emitters: Dictionary[String, OrderedPointBlocks] = {}  # faction -> those of them with a radar transmitting, in unit order
	var position := PackedVector2Array()
	var mast := PackedFloat64Array()  # Detection.mast_or_altitude_m, both ends of a sight line
	var mast_root := PackedFloat64Array()  # its square root, the target's share of a radar horizon
	var signature := PackedFloat64Array()  # Detection.radar_signature_of
	var in_flight := PackedByteArray()
	var clutter := PackedFloat64Array()  # Detection.clutter_factor, for a target on the surface
	var emitting := PackedByteArray()  # Unit.radar_emitting
	var power := PackedFloat64Array()  # Detection.emitted_radar_power. Negative until first use.
	var emitter_root := PackedFloat64Array()  # square root of Detection.emitter_height_m
	## Sight lines already walked this cycle, observer-major: 0 not yet, 1 clear, 2 masked. A
	## radar plot and an ESM bearing from the same unit on the same contact share one walk.
	# Allocate only the rows actually visited this slice, and only on
	# charts where there is a terrain query. Embarked aircraft share the
	# actor index space but seldom need a row of their own.
	var masks: Array[PackedByteArray] = []
	var max_noise_root := 0.0
	var any_ping := false
	## Noisy units still due a bottom sample, grouped by their side.
	var pending_samples: Dictionary[String, Dictionary] = {}
	var terrain := false
	var submerged := PackedByteArray()
	## Each convergence zone's range and half-width in turn, as Acoustics.zones gives them, read
	## once for the slice rather than for every pair weighed against them.
	var zone_bands := PackedFloat64Array()
	## Square root of Detection.acoustic_noise for a unit a passive sonar can hear at all, else 0.
	var noise_root := PackedFloat64Array()
	var pinging := PackedByteArray()  # Unit.active_sonar_emitting
	## Units whose sea-floor sample a sonar pair has already asked for this cycle. A pair let go
	## before the acoustic model still asks for what the model would have, so the sample under
	## every unit is refreshed on the same cycles as when every pair ran it.
	var floor_asked := PackedByteArray()

	## `fits`, when given, is RosterFits for this list; without it the fits are read afresh.
	func _init(list: Array[Unit], fits: RosterFits = null, indices: Variant = null) -> void:
		units = list
		if fits == null or not fits.matches(list):
			fits = RosterFits.new(list)
		var n := list.size()
		# Filled as locals and handed over at the end: every unit is written on every slice.
		var at_list := PackedVector2Array()
		var heights := PackedFloat64Array()
		var height_roots := PackedFloat64Array()
		var echoes := PackedFloat64Array()
		var flying := PackedByteArray()
		var clutters := PackedFloat64Array()
		var radiating_list := PackedByteArray()
		var antenna_roots := PackedFloat64Array()
		var sunk_list := PackedByteArray()
		var noise_roots := PackedFloat64Array()
		var pings := PackedByteArray()
		var asked := PackedByteArray()
		at_list.resize(n)
		heights.resize(n)
		height_roots.resize(n)
		echoes.resize(n)
		flying.resize(n)
		clutters.resize(n)
		radiating_list.resize(n)
		antenna_roots.resize(n)
		sunk_list.resize(n)
		noise_roots.resize(n)
		pings.resize(n)
		asked.resize(n)
		# Only a unit that has the flag, or the figure, is written below.
		flying.fill(0)
		radiating_list.fill(0)
		sunk_list.fill(0)
		pings.fill(0)
		asked.fill(0)
		antenna_roots.fill(0.0)
		noise_roots.fill(0.0)
		power.resize(n)
		power.fill(-1.0)
		terrain = not Terrain.is_empty()
		if terrain:
			masks.resize(n)
		for z: Dictionary in Acoustics.zones():
			zone_bands.append(float(z["range_nm"]))
			zone_bands.append(float(z["half_width_nm"]))
		var engageable := PackedInt32Array()
		var factions: Dictionary = {}
		# The Detection and Unit questions below are answered from the fits and the unit's own
		# fields with the same arithmetic in the same order, because every unit is asked them on
		# every slice: an engageable aircraft is always in flight, and Detection.clutter_factor is
		# one of two figures for the whole cycle.
		var small_clutter := Detection.clutter_factor(0.0)
		var floor_generation := Bathymetry.generation
		var fit_air := fits.air
		var fit_land := fits.land
		var fit_radar := fits.radar
		var fit_mast := fits.mast
		var fit_antenna := fits.antenna
		var fit_signature := fits.signature
		var top_noise := 0.0
		var pinged := false
		for i: int in (n if indices == null else indices):
			var u := list[i]
			var air := fit_air[i] == 1
			if not u.alive or (air and u.flight_state != Unit.FlightState.AIRBORNE and u.flight_state != Unit.FlightState.RECOVERING):
				continue  # RosterFits.engageable
			engageable.append(i)
			factions[u.faction] = true
			var at := u.position
			at_list[i] = at
			var depth := u.depth_m
			var sunk := depth > Unit.PERISCOPE_DEPTH_M  # Unit.submerged
			var land := fit_land[i] == 1
			# Detection.mast_or_altitude_m
			var height := 0.0
			if air:
				height = u.altitude_m
			elif sunk:
				height = 0.0
			elif land:
				height = Terrain.elevation_at(at) + fit_mast[i]
			else:
				height = fit_mast[i]
			heights[i] = height
			var root := sqrt(maxf(height, 0.0))
			height_roots[i] = root
			# Detection.radar_signature_of, asked outright only at periscope depth.
			var echo := 0.0
			if air or not (sunk or depth > 0.5):
				echo = fit_signature[i]
			elif not sunk:
				echo = Detection.radar_signature_of(u)
			echoes[i] = echo
			clutters[i] = 1.0 if echo >= Detection.SMALL_TARGET_SIGNATURE else small_clutter
			if air:
				flying[i] = 1
			# Unit.radar_emitting, and Detection.emitter_height_m for one that is.
			if u.radar_on and fit_radar[i] == 1 and not sunk and (not air or u.flight_state == Unit.FlightState.AIRBORNE):
				radiating_list[i] = 1
				var antenna := 0.0
				if air:
					antenna = u.altitude_m
				else:
					antenna = fit_antenna[i]
					if land:
						antenna += Terrain.elevation_at(at)
					antenna = maxf(antenna, 5.0)
				var antenna_root := sqrt(maxf(antenna, 0.0))
				antenna_roots[i] = antenna_root
			if sunk:
				sunk_list[i] = 1
			if u.active_sonar_on and u.active_sonar_emitting():
				pings[i] = 1
				pinged = true
			var current := u.bottom_generation == floor_generation and at.distance_squared_to(u.bottom_sampled_at) <= 0.25  # Acoustics.sample_current
			if current:
				asked[i] = 1
			if not air and not land:
				var noise := sqrt(maxf(Detection.acoustic_noise(u), 0.0))
				noise_roots[i] = noise
				top_noise = maxf(top_noise, noise)
				if noise > 0.0 and not current:
					if not pending_samples.has(u.faction):
						pending_samples[u.faction] = {}
					pending_samples[u.faction][i] = true
		position = at_list
		mast = heights
		mast_root = height_roots
		signature = echoes
		in_flight = flying
		clutter = clutters
		emitting = radiating_list
		emitter_root = antenna_roots
		submerged = sunk_list
		noise_root = noise_roots
		pinging = pings
		floor_asked = asked
		max_noise_root = top_noise
		any_ping = pinged
		for faction in factions:
			var list_for := PackedInt32Array()
			var emitting_for := PackedInt32Array()
			for i in engageable:
				if list[i].faction != faction:
					list_for.append(i)
					if emitting[i]:
						emitting_for.append(i)
			others[faction] = OrderedPointBlocks.new(position, list_for, mast_root)
			emitters[faction] = OrderedPointBlocks.new(position, emitting_for, emitter_root)


	## Out-of-range pairs can still refresh the saved sea floor under either
	## unit. If the listener needs a sample, the first audible target matters.
	## Otherwise only unsampled targets need to join the normal range search.
	func sonar_candidates(oi: int, cap: float, listens: bool, hull: SensorSpec = null) -> PackedInt32Array:
		var observer := units[oi]
		var targets := others[observer.faction]
		var nearby := targets.query(position[oi], cap)
		if not listens or (pending_samples.is_empty() and floor_asked[oi] != 0):
			return nearby
		var all_targets := targets.query(position[oi], INF)
		if nearby.size() == all_targets.size():
			return nearby
		if floor_asked[oi] == 0:
			# One unbaffled path is enough to refresh the listener's sample.
			# The full scan below usually stops on its first target.
			for ti: int in all_targets:
				if noise_root[ti] > 0.0 and (hull == null or not Detection.baffled(observer, hull, position[ti])):
					_include(nearby, ti)
					break
		for faction in pending_samples:
			if faction == observer.faction:
				continue
			for ti: int in pending_samples[faction]:
				_include(nearby, ti)
		return nearby


	## Preserve the order of plots and random draws, even when a unit both
	## needs a floor sample and lies inside a retained block.
	static func _include(nearby: PackedInt32Array, ti: int) -> void:
		var at := nearby.bsearch(ti)
		if at == nearby.size() or nearby[at] != ti:
			nearby.insert(at, ti)


	func sample_floor(i: int) -> void:
		if floor_asked[i] != 0:
			return
		Acoustics.bottom_m(units[i])
		floor_asked[i] = 1
		if noise_root[i] > 0.0:
			var faction := units[i].faction
			var pending := pending_samples[faction]
			pending.erase(i)
			if pending.is_empty():
				pending_samples.erase(faction)

	## Detection.terrain_masks for this ordered pair, walked at most once a cycle.
	func masked(observer: int, target: int) -> bool:
		if not terrain:
			return false
		if masks[observer].is_empty():
			masks[observer].resize(units.size())
			masks[observer].fill(0)
		var known := masks[observer][target]
		if known == 0:
			known = 2 if Terrain.masks_line_of_sight(position[observer], mast[observer], position[target], mast[target]) else 1
			masks[observer][target] = known
		return known == 2


## A new engagement starts a new cycle.
func reset() -> void:
	_accum = SLICE_DT - SENSOR_DT
	_slice = 0
	_cycle_at = 0.0
	_plan = []
	_work = {}
	_fits = null


func tick(dt: float) -> void:
	_accum += dt
	while _accum >= SLICE_DT - 1e-6:
		_accum -= SLICE_DT
		run_slice(SimClock.sim_time)


## The next slice of the cycle.
func run_slice(now: float) -> void:
	if _slice == 0 or _plan.size() != SLICES:
		if _slice == 0:
			_cycle_at = now
		_deal()
	_run(now, _cycle_at, _plan[_slice], _slice == SLICES - 1)
	_slice = (_slice + 1) % SLICES


## A whole cycle at once: every observer in unit order, then the buoys, the plots and the rounds.
func run_cycle(now: float) -> void:
	_run(now, now, unit_manager.tick_roster().indices, true)


## Deals the cycle's observers to its slices, the heaviest first, each to the slice with the least
## work so far (the earlier on a tie), so that each tick carries about a quarter of it; a small
## cycle all to the first.
func _deal() -> void:
	var listed := unit_manager.units
	var fits := _roster_fits()
	var order := PackedInt32Array()  # the engageable units, in unit order
	var weights := PackedInt32Array()
	var work := {}
	var total := 0
	for i in unit_manager.tick_roster().indices:
		if fits.engageable(listed[i], i):
			var filed := int(_work.get(i, 0))
			work[i] = filed
			order.append(i)
			weights.append(filed + OBSERVER_WORK)
			total += filed + OBSERVER_WORK
	_work = work
	if total < SPREAD_MIN_WORK:
		_plan = [order]
		for k in range(1, SLICES):
			_plan.append(PackedInt32Array())
		return
	# Heaviest first, the lower unit index on a tie: one key per observer, sorted natively, in place
	# of a comparison called back for every pair the sort weighs.
	var keys := PackedInt64Array()
	keys.resize(order.size())
	for k in order.size():
		keys[k] = (DEAL_KEY_SPAN - weights[k]) * DEAL_KEY_SPAN + k
	keys.sort()
	var loads := PackedInt32Array()
	loads.resize(SLICES)
	loads.fill(0)
	var dealt: Array[PackedInt32Array] = []
	dealt.resize(SLICES)
	for key in keys:
		var k := key % DEAL_KEY_SPAN
		var lightest := 0
		for slice in range(1, SLICES):
			if loads[slice] < loads[lightest]:
				lightest = slice
		dealt[lightest].append(order[k])
		loads[lightest] += weights[k]
	_plan = []
	for share in dealt:
		share.sort()
		_plan.append(share)


## Wider than any observer's work and any roster: _deal's sort key is weight and place in one.
const DEAL_KEY_SPAN := 1 << 30


## The roster's fits, read afresh when the roster has changed.
func _roster_fits() -> RosterFits:
	var listed := unit_manager.units
	if _fits == null or not _fits.matches(listed):
		_fits = RosterFits.new(listed)
	return _fits


func _run(now: float, cycle: float, observers: Variant, closes: bool) -> void:
	track_manager.cycle_at = cycle
	if observers.is_empty() and not closes:
		return  # a slice a small cycle left with nothing to do
	var setup := Time.get_ticks_usec()
	var fits := _roster_fits()
	Detection.refresh_jammers(fits.jammers)
	Detection.begin_jamming_batch()
	var spent := [0, 0, 0, 0]  # radar, sonar, ESM and lookout time, in microseconds
	var reference: GDScript = load(REFERENCE_PASSES) if reference_path else null
	var facts: CycleFacts = null if reference != null or observers.is_empty() else CycleFacts.new(unit_manager.units, fits, unit_manager.tick_roster().indices)
	var cz_outer := _cz_outer_nm()
	Debug.time_add("sensors/setup", Time.get_ticks_usec() - setup)
	for i: int in observers:
		var observer := unit_manager.units[i]
		if not observer.is_engageable():
			continue
		var filed := track_manager.picture_filings
		# One observer at a time, radar then sonar then ESM then the lookouts, whichever path runs:
		# that order is the order of the random draws, and so of every seeded outcome.
		if reference != null:
			reference.run_observer(self, observer, cz_outer, now, spent)
			_work[i] = track_manager.picture_filings - filed
			continue
		var at := Time.get_ticks_usec()
		var fit := fits.antenna_sets[i]
		# Any aircraft here is off the deck. Its altitude sets the
		# height of every antenna, including during recovery.
		if fit == null or (fits.air[i] == 1 and observer.altitude_m != fit.altitude_m):
			fit = Antennas.new(observer)
			if fits.air[i] == 1:
				fits.antenna_sets[i] = fit
		_radar_pass_indexed(facts, i, now, fit)
		var mid := Time.get_ticks_usec()
		_sonar_pass_indexed(facts, i, cz_outer, now)
		var late := Time.get_ticks_usec()
		_esm_pass_indexed(facts, i, now, fit)
		var seen := Time.get_ticks_usec()
		_visual_pass_indexed(facts, i, now)
		spent[0] += mid - at
		spent[1] += late - mid
		spent[2] += seen - late
		spent[3] += Time.get_ticks_usec() - seen
		_work[i] = track_manager.picture_filings - filed
	Debug.time_add("sensors/radar", spent[0])
	Debug.time_add("sensors/sonar", spent[1])
	Debug.time_add("sensors/esm", spent[2])
	Debug.time_add("sensors/visual", spent[3])
	if closes:
		var step := Time.get_ticks_usec()
		_buoy_pass(now)
		Debug.time_add("sensors/buoys", Time.get_ticks_usec() - step)
		step = Time.get_ticks_usec()
		_effects_pass(now)
		Debug.time_add("sensors/effects", Time.get_ticks_usec() - step)
		step = Time.get_ticks_usec()
		track_manager.tick(now, SENSOR_DT)
		Debug.time_add("sensors/tracks", Time.get_ticks_usec() - step)
		step = Time.get_ticks_usec()
		_detect_weapons(now)
		Debug.time_add("sensors/weapons", Time.get_ticks_usec() - step)
		track_manager.cycle_at = NAN
	Detection.end_jamming_batch()


## The radar pass on the cycle's figures. The same arithmetic as Detection.radar_quality and
## radar_sensor_for, in the same order, so every range, quality and credited set is bit for bit
## what the reference computes. A pair is let go as soon as it is out of unjammed reach, because a
## jammer only ever shortens it.
func _radar_pass_indexed(facts: CycleFacts, oi: int, now: float, fit: Antennas) -> void:
	var observer := facts.units[oi]
	if not facts.emitting[oi]:
		return
	var rate := fit.classify_rate
	var efficiency := observer.sensor_efficiency()
	var sets := fit.radars
	var air_reach := fit.air_reach
	var surface_reach := fit.surface_reach
	var height_root := fit.radar_roots
	var highest_root := fit.highest_radar
	var single := sets.size() == 1
	var terrain := facts.terrain
	var from := facts.position[oi]
	var horizon := Detection.HORIZON_K * efficiency
	# A distant high aircraft can be within the horizon without bringing
	# every ship and submarine below it into the same search.
	var signatures := facts.signature
	var roots := facts.mast_root
	var positions := facts.position
	for ti: int in facts.others[observer.faction].query(from, highest_root * horizon, horizon):
		var signature := signatures[ti]
		if signature <= 0.0:
			continue
		var target_root := roots[ti]
		# Beyond the highest antenna's horizon no set can reach, and clutter and jamming only
		# shorten a reach: let the pair go before weighing every set.
		var d := from.distance_to(positions[ti])
		var ceiling := Detection.HORIZON_K * (highest_root + target_root)
		if d > ceiling * efficiency:
			continue
		var airborne := facts.in_flight[ti] == 1
		var reach := air_reach if airborne else surface_reach
		var best := 0.0
		var sensor: SensorSpec = null
		if single:
			best = minf(reach[0] * signature, ceiling)
			sensor = sets[0]
		else:
			for k in sets.size():
				var r := minf(reach[k] * signature, Detection.HORIZON_K * (height_root[k] + target_root))
				if r > best:
					best = r
					sensor = sets[k]
		var r := best * efficiency if airborne else best * efficiency * facts.clutter[ti]
		if r <= 0.0 or d > r:
			continue
		r *= Detection.jam_penalty(observer, positions[ti])
		if r <= 0.0 or d > r:
			continue
		if terrain and facts.masked(oi, ti):
			continue  # in range, but there is a hill in the way
		var q := clampf(1.0 - d / r, 0.0, 1.0)
		if q <= 0.0:
			continue
		var target := facts.units[ti]
		var sigma := OBS_SIGMA_BASE_NM + OBS_SIGMA_PER_NM * d
		var obs := target.position + Vector2(rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))
		var c := SensorContact.make(target, obs, TrackManager.BASE_ERROR_NM + TrackManager.ERROR_PER_NM * d, q, rate, d, "radar", observer, sensor)
		track_manager.observe_contact(observer.faction, c, now, SENSOR_DT)


## The outer edge of the last convergence zone, 0 with none.
func _cz_outer_nm() -> float:
	var cz_outer := 0.0
	for z: Dictionary in Acoustics.zones():
		cz_outer = maxf(cz_outer, float(z["range_nm"]) + float(z["half_width_nm"]))
	return cz_outer


## The sonar pass over the cycle's list of other sides' units. The water is left to the same
## Detection and Acoustics calls, in the same order, as the reference, but only for a pair that
## could be in some reach: the furthest anything could be heard is worked out from the listener's
## sets and the target's noise before the acoustic model runs, since the water only ever shortens it.
func _sonar_pass_indexed(facts: CycleFacts, oi: int, cz_outer: float, now: float) -> void:
	var observer := facts.units[oi]
	if not observer.has_sonar():
		return
	# Read readiness once per set for all three bounds and the classification rate.
	var rate := 0.0
	var active_ceiling := 0.0
	# Each set's direct-path figure less the target's noise, and its share of an active
	# transmission heard: Detection.passive_sonar_range_nm and active_sonar_detection_nm before the
	# baffles and the water.
	var efficiency := observer.sensor_efficiency()
	var environment := Detection.sonar_environment_factor()
	var passive_k := 0.0
	var emission_k := 0.0
	var all_round := false  # some set that hears has no baffles
	var baffled_set: SensorSpec = null  # a set that hears, with the hull's arc astern
	var zones := false
	for s in observer.sensors:
		if s.kind != "sonar":
			continue
		if s.cz_capable:
			zones = true
		if not Detection.sonar_sensor_ready(observer, s):
			continue
		rate = maxf(rate, s.classify_rate)
		if facts.pinging[oi]:
			active_ceiling = maxf(active_ceiling, s.active_range_nm)
		if s.passive_sensitivity_nm <= 0.0:
			continue
		var self_noise := Detection.self_noise_factor(observer, s)
		passive_k = maxf(passive_k, s.passive_sensitivity_nm * self_noise * efficiency * environment)
		emission_k = maxf(emission_k, s.passive_sensitivity_nm * Detection.PING_INTERCEPT_GAIN * self_noise)
		if Detection.has_baffles(observer, s):
			baffled_set = s
		else:
			all_round = true
	active_ceiling *= efficiency
	emission_k *= environment * efficiency
	var listens := all_round or baffled_set != null
	var cz_reach := cz_outer if zones else 0.0
	var from := facts.position[oi]
	# Outside these upper bounds only the saved sea floor can change.
	var cap := maxf(cz_reach, maxf(active_ceiling, passive_k * facts.max_noise_root))
	if facts.any_ping:
		cap = maxf(cap, emission_k)
	# Most pairs are let go below without weighing anything, so the figures they read are held here.
	var flying := facts.in_flight
	var pinging := facts.pinging
	var positions := facts.position
	var noise_roots := facts.noise_root
	var bands := facts.zone_bands
	for ti: int in facts.sonar_candidates(oi, cap, listens, null if all_round else baffled_set):
		# Every engageable aircraft is in flight, so this is Unit.is_aircraft.
		var airborne := flying[ti] == 1
		var pings := pinging[ti] == 1
		if airborne and not pings:
			continue
		var d := from.distance_to(positions[ti])
		var bound := passive_k * noise_roots[ti]
		if pings:
			bound = maxf(bound, emission_k)
		if d > active_ceiling and d > bound * (1.0 + 1e-9) + 1e-9 and not (d <= cz_reach and _in_zone_band(bands, d, cz_reach)):
			# Out of every reach. The model would still have sampled the floor under both ends of a
			# path it weighed, and that sample is kept, so take it as the model would have.
			if listens and facts.noise_root[ti] > 0.0 and (facts.floor_asked[oi] == 0 or facts.floor_asked[ti] == 0):
				if all_round or not Detection.baffled(observer, baffled_set, positions[ti]):
					facts.sample_floor(oi)
					facts.sample_floor(ti)
			continue
		var target := facts.units[ti]
		sonar_pairs_weighed += 1
		var active_reach := Detection.active_sonar_reach_nm(observer, target) if active_ceiling > 0.0 and d <= active_ceiling and not airborne else 0.0
		# Detection.best_passive_sonar, without a dictionary for every pair.
		var reach := 0.0
		var sensor: SensorSpec = null
		for s in observer.sensors:
			if s.kind != "sonar":
				continue
			var r := Detection.passive_sonar_range_nm(observer, s, target)
			if r > reach:
				reach = r
				sensor = s
		if pings:
			var receiver := Detection.ping_receiver(observer, target)
			var emission := Detection.ping_reach_nm(observer, receiver)
			if emission > reach:
				reach = emission
				sensor = receiver
		# Zero means no echo, including a stowed set directly over a boat.
		var in_active_reach := active_reach > 0.0 and d <= active_reach
		var in_passive_reach := sensor != null and reach > 0.0 and d <= reach
		if in_active_reach or in_passive_reach:
			if Detection.acoustic_path_blocked(observer, target):
				continue  # sound does not go through rock, pinging or listening
			if in_active_reach:
				_report_active(observer, target, d, active_reach, rate, now)
			else:
				_report_passive(observer, target, d, reach, sensor, rate, now)
		elif d <= cz_reach:
			_try_convergence_zone(observer, target, d, rate, now)


## Whether a range falls inside a convergence-zone annulus that reaches no further than `outer`.
## `bands` is CycleFacts.zone_bands.
static func _in_zone_band(bands: PackedFloat64Array, d: float, outer: float) -> bool:
	if outer <= 0.0 or d > outer:
		return false
	for k in range(0, bands.size(), 2):
		if absf(d - bands[k]) <= bands[k + 1]:
			return true
	return false


## Out of direct-path reach, a loud enough source can still be heard where its sound comes back up
## in a convergence zone, provided no land lies between and the water is deep the whole way.
## Checked after everything cheaper has failed, because both of those walk the path.
func _try_convergence_zone(observer: Unit, target: Unit, d: float, rate: float, now: float) -> void:
	for s in observer.sensors:
		if s.kind != "sonar" or not s.cz_capable:
			continue
		var direct := Detection.passive_sonar_range_nm(observer, s, target, false)
		var zone := Acoustics.cz_zone_for(s, d, direct)
		if zone.is_empty():
			continue
		# The annulus first and the walks after: both are dear, and either bars the zone.
		if Detection.acoustic_path_blocked(observer, target) or not Acoustics.deep_water_path(observer.position, target.position):
			return
		_report_cz(observer, target, d, zone, s, rate, now)
		return


func _report_active(observer: Unit, target: Unit, d: float, reach: float, rate: float, now: float) -> void:
	var obs := target.position + Vector2(rng.randfn(0.0, ACTIVE_SONAR_SIGMA_NM), rng.randfn(0.0, ACTIVE_SONAR_SIGMA_NM))
	var c := SensorContact.make(target, obs, ACTIVE_SONAR_SIGMA_NM * 3.0, clampf(1.0 - d / maxf(reach, 0.1), 0.0, 1.0), rate, d, "sonar_active", observer, Detection.active_sonar_sensor_for(observer, target))
	track_manager.observe_contact(observer.faction, c, now, SENSOR_DT)


## A bearing report is a line as long as the reach the contact was heard at: a quiet boat heard at
## all is close, whatever the set's catalogue range against a loud one. Range and confidence come
## only from crossing measurements in TrackManager, never the target's range.
func _report_passive(observer: Unit, target: Unit, d: float, reach: float, sensor: SensorSpec, rate: float, now: float) -> void:
	var bearing := Geo.bearing_deg(observer.position, target.position) + rng.randfn(0.0, sensor.bearing_accuracy_deg)
	var c := _bearing_contact(target, observer, bearing, sensor.bearing_accuracy_deg, reach, "sonar_passive", sensor)
	c.quality = clampf(1.0 - d / reach, 0.0, 1.0)
	c.classify_rate = rate
	track_manager.observe_contact(observer.faction, c, now, SENSOR_DT)


## `search_range` is how far along the bearing the contact can be: the line's length.
## `key`, when given, is the listener's bearing key for `source`, worked out once for a pass.
func _bearing_contact(target: Unit, observer: Unit, bearing: float, accuracy: float, search_range: float, source: String, sensor: SensorSpec, key := "") -> SensorContact:
	var c := SensorContact.new()
	var estimate := maxf(search_range * INITIAL_RANGE_FRACTION, 0.3)
	c.range_nm = estimate
	c.target = target
	c.observer = observer
	c.bearing_origin = observer.position
	c.bearing_key = key if key != "" else _bearing_key(observer, source)
	c.bearing_accuracy_deg = accuracy
	c.bearing_range_limit_nm = search_range * REACH_MARGIN
	c.bearing_speed_limit_kn = 1200.0 if source == "esm" else 70.0
	c.position = observer.position + Geo.heading_to_vector(bearing) * estimate
	c.error_minor_nm = maxf(estimate * tan(deg_to_rad(accuracy * 2.0)), 0.2)
	c.error_major_nm = maxf(search_range * 0.5, c.error_minor_nm)
	c.error_axis_deg = bearing
	c.bearing_only = true
	c.source = source
	c.set_sensor(sensor)
	return c


static func _bearing_key(observer: Unit, source: String) -> String:
	return "unit:" + TrackManager._unit_key(observer) + ":" + source


## A convergence-zone ring contributes its measured propagation band, not an exact range.
func _report_cz(observer: Unit, target: Unit, _d: float, zone: Dictionary, sensor: SensorSpec, rate: float, now: float) -> void:
	var accuracy := sensor.bearing_accuracy_deg * CZ_BEARING_PENALTY
	var bearing := Geo.bearing_deg(observer.position, target.position) + rng.randfn(0.0, accuracy)
	var zone_range: float = zone["range_nm"]
	var half_width: float = zone["half_width_nm"]
	var c := _bearing_contact(target, observer, bearing, accuracy, zone_range, "sonar_cz", sensor)
	c.bearing_range_limit_nm = (zone_range + half_width) * REACH_MARGIN
	c.range_nm = zone_range
	c.position = observer.position + Geo.heading_to_vector(bearing) * zone_range
	c.error_minor_nm = maxf(zone_range * tan(deg_to_rad(accuracy * 2.0)), 0.3)
	c.error_major_nm = maxf(half_width, c.error_minor_nm)
	c.quality = CZ_QUALITY / float(zone["index"])
	c.classify_rate = rate * CZ_CLASSIFY_FACTOR
	track_manager.observe_contact(observer.faction, c, now, SENSOR_DT)


## Anything that transmits can be heard transmitting. ESM gives a bearing and a very good idea of
## what kind of ship is at the other end, without the listener radiating at all. It is the reason
## turning a radar off is a decision rather than a handicap.
##
## The pass works on the cycle's figures: Detection.best_esm's arithmetic in its order, with each
## emitter's power and antenna height taken at most once per slice.
func _esm_pass_indexed(facts: CycleFacts, oi: int, now: float, fit: Antennas) -> void:
	var observer := facts.units[oi]
	var sets := fit.receivers
	if sets.is_empty() or facts.submerged[oi]:
		return
	var gains := fit.gains
	var height_root := fit.esm_roots
	var lines := fit.lines
	var key := ""
	var efficiency := observer.sensor_efficiency()
	var highest_root := fit.highest_esm
	var single := sets.size() == 1
	var first_gain := gains[0]
	var terrain := facts.terrain
	var from := facts.position[oi]
	var horizon := Detection.HORIZON_K * efficiency
	var positions := facts.position
	var emitter_roots := facts.emitter_root
	# Consecutive bearings on the same receiver share its details. Keep
	# the scratch report local to this observer and this one pass.
	var report: SensorContact
	var receiver := -1
	for ti: int in facts.emitters[observer.faction].query(from, highest_root * horizon, horizon):
		# No set hears past the line of sight from its own height to the emitter's.
		var d := from.distance_to(positions[ti])
		var ceiling := Detection.HORIZON_K * (highest_root + emitter_roots[ti])
		if d > ceiling * efficiency:
			continue
		# A transmitter can be outside every receiver's horizon. Measure it
		# on the first look that reaches it and reuse that value this slice.
		var power := facts.power[ti]
		if power < 0.0:
			power = Detection.emitted_radar_power(facts.units[ti])
			facts.power[ti] = power
		if power <= 0.0:
			continue
		# With one set the broad-phase ceiling is already its exact horizon.
		# For mixed installations preserve the first set winning a tie.
		var best := 0
		var reach := 0.0
		if single:
			reach = minf(power * first_gain, ceiling) * efficiency
		else:
			for k in sets.size():
				var r := minf(power * gains[k], Detection.HORIZON_K * (height_root[k] + emitter_roots[ti])) * efficiency
				if r > reach:
					reach = r
					best = k
		if reach <= 0.0 or d > reach:
			continue
		if terrain and facts.masked(oi, ti):
			continue
		if receiver < 0:
			key = _bearing_key(observer, "esm")
		# TrackManager normally copies the fields synchronously. If a
		# consumer kept the report itself, that observation must stay intact.
		if best != receiver or report.get_reference_count() > 1 or report.bearing_origin != observer.position:
			report = null
			receiver = best
		report = _report_esm(observer, facts.units[ti], d, reach, sets[best], now, lines[best], key, report)


## The line is as long as the set's nominal reach against a ship's search radar. The reach against
## this emitter is not used for it: that follows the emitter's own height, which an intercept does
## not measure.
## `line`, when given, is Detection.nominal_esm_range_nm for the set and `key` the listener's ESM
## bearing key. A scratch report may be supplied for the same set and origin.
## The emitter, bearing, plotted position and quality are new on every look.
func _report_esm(observer: Unit, emitter: Unit, d: float, reach: float, sensor: SensorSpec, now: float, line := -1.0, key := "", report: SensorContact = null) -> SensorContact:
	var bearing := Geo.bearing_deg(observer.position, emitter.position) + rng.randfn(0.0, sensor.bearing_accuracy_deg)
	if report == null:
		var length := line if line >= 0.0 else Detection.nominal_esm_range_nm(observer, sensor)
		report = _bearing_contact(emitter, observer, bearing, sensor.bearing_accuracy_deg, length, "esm", sensor, key)
		report.bearing_range_limit_nm = maxf(report.bearing_range_limit_nm, ESM_SOLUTION_LIMIT_NM)
		report.classify_rate = sensor.classify_rate * ESM_CLASSIFY_BONUS
	else:
		report.target = emitter
		report.position = observer.position + Geo.heading_to_vector(bearing) * report.range_nm
		report.error_axis_deg = bearing
	report.quality = clampf(1.0 - d / reach, 0.0, 1.0)
	track_manager.observe_contact(observer.faction, report, now, SENSOR_DT)
	return report


## The lookout pass on the cycle's figures: the other sides' units only, and none further than the
## longest look the light and the weather allow before anything else is worked out for it. The
## same tests in the same order as the reference's pair-by-pair pass, so the same reports and the
## same draws.
func _visual_pass_indexed(facts: CycleFacts, oi: int, now: float) -> void:
	if facts.submerged[oi] == 1:
		return
	var observer := facts.units[oi]
	var light := Detection.visual_light_factor()
	var visibility := float(Detection.environment.get("visibility_nm", 12.0))
	var furthest := minf(6.0 * light, visibility) + 1e-9
	var furthest_squared := furthest * furthest
	var own_height := facts.mast[oi]
	var from := facts.position[oi]
	var submerged := facts.submerged
	var positions := facts.position
	for ti: int in facts.others[observer.faction].query(from, furthest):
		if submerged[ti] == 1 or from.distance_squared_to(positions[ti]) > furthest_squared:
			continue
		lookout_pairs_weighed += 1
		var target := facts.units[ti]
		var d := from.distance_to(positions[ti])
		var limit := 3.0 if target.is_aircraft() else 6.0
		var height := facts.mast[ti]
		var error := 0.08
		if target.is_submarine() and target.at_periscope_depth():
			limit = (SNORKEL_SIGHTING_NM if SubmarinePower.snorkelling(target) else PERISCOPE_SIGHTING_NM) * clampf(1.0 - 0.12 * Detection.sea_state, 0.25, 1.0)
			height = PERISCOPE_HEIGHT_M
			error = 0.3
		limit = minf(limit * light, visibility)
		var slant := Vector2(d, (own_height - height) / METRES_PER_NM).length()
		if slant > limit:
			continue
		if d > Detection.radar_horizon_nm(own_height, height):
			continue
		if Detection.cloud_between(own_height, height):
			continue
		if facts.masked(oi, ti):
			continue  # the same sight line, mast to mast, as a radar's: one walk serves both
		_report_visual(observer, target, d, slant, limit, error, now)


## Recognition needs a close, unobscured look. This is separate from radar, so an EMCON patrol
## can identify a ship. These distances are conservative gameplay optical recognition limits.
const PERISCOPE_SIGHTING_NM := 1.5  # GAMEPLAY_ESTIMATE
const SNORKEL_SIGHTING_NM := 3.0
const PERISCOPE_HEIGHT_M := 1.0
## A class is recognised at the limit of a look; a name is read at this fraction of it.
const VISUAL_NAME_FRACTION := 0.5
const METRES_PER_NM := 1852.0


func _report_visual(observer: Unit, target: Unit, d: float, slant: float, limit: float, error: float, now: float) -> void:
	var c := SensorContact.make(target, target.position + Vector2(rng.randfn(0.0, error), rng.randfn(0.0, error)) if error > 0.1 else target.position, error, 1.0, 1.0, d, "visual", observer)
	c.visual_identification = true
	c.visual_named = slant <= limit * VISUAL_NAME_FRACTION
	c.visible_damage = Detection.visible_damage(target)
	c.sensor_id = "lookout"
	c.sensor_name = "Visual recognition"
	track_manager.observe_contact(observer.faction, c, now, SENSOR_DT)


## A directional buoy reports a bearing. A field resolves range only with useful geometry.
func _buoy_pass(now: float) -> void:
	if aviation_manager == null or aviation_manager.sonobuoys.is_empty():
		return
	var holds: Dictionary = {}  # faction -> {target -> Array[Sonobuoy]}
	for b in aviation_manager.sonobuoys:
		if not b.alive_at(now):
			continue
		for target in unit_manager.tick_roster().active:
			if target.faction == b.faction or not target.is_engageable() or target.is_aircraft():
				continue
			var reach := b.reach_against(target)
			if reach <= 0.0 or b.position.distance_to(target.position) > reach:
				continue
			if Terrain.blocks_path(b.position, target.position):
				continue
			if not holds.has(b.faction):
				holds[b.faction] = {}
			if not holds[b.faction].has(target):
				holds[b.faction][target] = []
			holds[b.faction][target].append(b)
	for faction in holds:
		for target: Unit in holds[faction]:
			var buoys: Array = holds[faction][target]
			_report_buoys(faction, target, buoys, now)


## Who notices what has happened to somebody: every hit and loss still to be noticed is put to every
## unit of the sides that hold the contact, then to the buoys, by one rule (Detection.effect_evidence)
## for all of them. A dead unit is on no other pass's lists, so this is where a sinking is seen. The
## strongest reports are filed first, in roster order, so a ship heard and seen to go down is one
## report. Nothing is drawn from the random stream, and with nothing pending nothing is done.
func _effects_pass(now: float) -> void:
	if track_manager.pending_effects.is_empty():
		return
	for effect: Dictionary in track_manager.pending_effects:
		var sides := track_manager.sides_holding(effect["unit"])
		sides.erase(effect["side"])
		if sides.is_empty():
			continue
		var fresh := now - float(effect["time"]) <= TrackManager.HIT_EFFECT_S
		var reports: Array = []
		for observer in unit_manager.tick_roster().active:
			if not sides.has(observer.faction) or not observer.is_engageable():
				continue
			var on_radar := fresh and track_manager.held_on_radar(observer, effect["unit"], float(effect["time"]))
			var evidence := Detection.effect_evidence(observer, effect, fresh, on_radar, now)
			if not evidence.is_empty():
				reports.append([observer.faction, observer, evidence, ""])
		if fresh and aviation_manager != null:
			for b in aviation_manager.sonobuoys:
				if sides.has(b.faction) and b.alive_at(now):
					var heard := Detection.heard_effect(b.position, effect)
					if not heard.is_empty():
						reports.append([b.faction, null, heard, "Sonobuoys"])
		for rank in range(Track.ASSESSMENTS.size() - 1, 0, -1):
			for r: Array in reports:
				if Track.assessment_rank(r[2]["state"]) == rank:
					track_manager.observe_effect(r[0], r[1], effect, r[2], now, r[3])
	track_manager.settle_effects(now)


func _report_buoys(faction: String, target: Unit, buoys: Array, now: float) -> void:
	# Each directional buoy sends a bearing. Coincident or nearly parallel bearings add
	# detection coverage but do not manufacture a precision fix.
	for b: Sonobuoy in buoys:
		var c := SensorContact.new()
		var bearing := Geo.bearing_deg(b.position, target.position) + rng.randfn(0.0, 1.5)
		var reach := maxf(b.reach_against(target), 0.5)
		var estimate := reach * INITIAL_RANGE_FRACTION
		c.range_nm = estimate
		c.target = target
		c.classify_rate = 0.8
		c.source = "sonobuoy"
		c.sensor_id = "sonobuoy"
		c.sensor_name = "Sonobuoy field" if buoys.size() >= 2 else "Sonobuoy"
		c.bearing_origin = b.position
		c.bearing_key = "buoy:%d" % b.id
		c.bearing_accuracy_deg = 1.5
		c.bearing_range_limit_nm = reach * REACH_MARGIN
		c.bearing_only = true
		c.position = b.position + Geo.heading_to_vector(bearing) * estimate
		c.error_axis_deg = bearing
		c.error_major_nm = reach * 0.5
		c.error_minor_nm = maxf(estimate * tan(deg_to_rad(3.0)), 0.2)
		c.quality = 0.5
		track_manager.observe_contact(faction, c, now, SENSOR_DT)


## Incoming rounds are found by radar above the water and by sonar below it. A sea-skimming
## missile stays below the horizon until it is close; a torpedo is heard, not seen. A ship keeping
## radar silence is not blind for it: an ESM set hears a missile's own radar seeker once that is
## searching, out to the radio horizon, and anyone on the surface or in the air sees a round that
## is nearly on top of them.
const WEAPON_SIGHTING_NM := 3.0  # GAMEPLAY_ESTIMATE: a lookout, a close-in mount's own director
## A radar seeker is switched on this many seeker ranges short of where it was sent.
const SEEKER_ON_FACTOR := 1.5


## Whether the round is transmitting: one that homes on its own radar, once it is locked on,
## searching, or near enough its aim point to have switched the seeker on. A round riding someone
## else's illumination, or homing on heat or on a radar, sends nothing.
static func seeker_radiating(w: Weapon) -> bool:
	var guidance := w.spec.guidance
	if w.spec.is_torpedo() or not guidance.contains("active") or guidance.contains("semi"):
		return false
	if w.phase == Weapon.Phase.TERMINAL or w.searching_on:
		return true
	var seeker := w.spec.seeker_range_nm * SEEKER_ON_FACTOR
	return seeker > 0.0 and w.position.distance_squared_to(w.aim_point) <= seeker * seeker


func _detect_weapons(now: float) -> void:
	if threat_manager == null or weapon_manager == null:
		return
	threat_manager.begin_cycle(now)
	if weapon_manager.in_flight.is_empty():
		return
	# Flatten the exact type/altitude range groups once. Do not rebuild each round's flight
	# profile and nested dictionary lookup for every radar installation in a large raid.
	var weapons: Array[Weapon] = []
	var group_indices := PackedInt32Array()
	var group_specs: Array[WeaponSpec] = []
	var group_altitudes := PackedFloat64Array()
	var group_torpedoes: Array[bool] = []
	var radiating := PackedByteArray()
	var groups := {}
	for w: Weapon in weapon_manager.in_flight:
		if w.phase == Weapon.Phase.DEAD:
			continue
		var altitude := w.flight_altitude_m()
		var heights: Dictionary = groups.get(w.spec, {})
		if not heights.has(altitude):
			heights[altitude] = group_specs.size()
			groups[w.spec] = heights
			group_specs.append(w.spec)
			group_altitudes.append(altitude)
			group_torpedoes.append(w.spec.is_torpedo())
		weapons.append(w)
		group_indices.append(heights[altitude])
		radiating.append(1 if seeker_radiating(w) else 0)
	var sighting := minf(WEAPON_SIGHTING_NM * Detection.visual_light_factor(), float(Detection.environment.get("visibility_nm", 12.0)))
	# What each group presents, the same for every observer: Detection.weapon_detection_range_nm's
	# share of the round's height and size, the clutter it rides in, and a torpedo's noise.
	var group_root := PackedFloat64Array()
	var group_signature := PackedFloat64Array()
	var group_clutter := PackedFloat64Array()
	var group_noise := PackedFloat64Array()
	var torpedoes := false
	for group in group_specs.size():
		var spec := group_specs[group]
		var altitude := group_altitudes[group]
		group_root.append(sqrt(maxf(spec.altitude_m if altitude < 0.0 else altitude, 0.0)))
		group_signature.append(spec.signature_factor)
		group_clutter.append(Detection.weapon_clutter_factor(spec, altitude))
		group_noise.append(sqrt(maxf(spec.acoustic_signature, 0.01)))
		torpedoes = torpedoes or group_torpedoes[group]
	var water := Detection.sonar_environment_factor()
	var filed := {}  # picture -> _RoundLooks
	for observer in unit_manager.tick_roster().active:
		if not observer.is_engageable():
			continue
		threat_manager.note_link(observer)
		var radar_up := observer.radar_emitting()
		var sonar_up := observer.has_sonar()
		var surfaced := not observer.submerged()
		if not radar_up and not sonar_up and not surfaced:
			continue
		var esm_root := -1.0
		var esm_accuracy := 0.0
		if surfaced:
			for s in observer.sensors:
				if s.kind == "esm":
					var root := sqrt(maxf(Detection.observer_height_m(observer, s), 0.0))
					if root > esm_root:
						esm_root = root
						esm_accuracy = s.bearing_accuracy_deg
		var esm_efficiency := observer.sensor_efficiency()
		# The observer's sets, once: Detection.best_weapon_detection_nm and torpedo_detection_nm
		# weigh each of them against every group in the same order with the same arithmetic.
		var radar_air := PackedFloat64Array()
		var radar_root := PackedFloat64Array()
		if radar_up:
			for s in observer.sensors:
				if s.kind == "radar":
					var height := Detection.observer_height_m(observer, s)
					radar_air.append(s.range_air_nm)
					radar_root.append(sqrt(maxf(s.antenna_height_m if height < 0.0 else height, 0.0)))
		var sonar_gain := PackedFloat64Array()
		var sonar_accuracy := INF  # of the best set listening
		if sonar_up and torpedoes:
			for s in observer.sensors:
				if s.kind == "sonar" and s.passive_sensitivity_nm > 0.0 and Detection.sonar_sensor_ready(observer, s):
					sonar_gain.append(s.passive_sensitivity_nm)
					sonar_gain.append(Detection.self_noise_factor(observer, s))
					sonar_accuracy = minf(sonar_accuracy, s.bearing_accuracy_deg)
		var reaches := PackedFloat64Array()
		var passive := PackedFloat64Array()  # the eye, and an intercept of a seeker that is transmitting
		var intercept := PackedFloat64Array()
		var furthest := 0.0
		for group in group_specs.size():
			var altitude := group_altitudes[group]
			var reach := 0.0
			if group_torpedoes[group] and sonar_up:
				for k in range(0, sonar_gain.size(), 2):
					reach = maxf(reach, sonar_gain[k] * group_noise[group] * sonar_gain[k + 1])
				reach = reach * water * esm_efficiency
			if not group_torpedoes[group] and radar_up:
				for k in radar_air.size():
					reach = maxf(reach, minf(radar_air[k] * group_signature[group], Detection.HORIZON_K * (radar_root[k] + group_root[group])))
				reach = reach * esm_efficiency * group_clutter[group]
			reaches.append(reach)
			var above_water := surfaced and not group_torpedoes[group]
			passive.append(sighting if above_water else 0.0)
			intercept.append(Detection.HORIZON_K * (esm_root + sqrt(maxf(altitude, 0.0))) * esm_efficiency if above_water and esm_root >= 0.0 else 0.0)
			furthest = maxf(furthest, maxf(reach, maxf(passive[group], intercept[group])))
		if furthest <= 0.0:
			continue
		var furthest_squared := furthest * furthest
		# A raid seen by a whole force is looked at many times over, and only the nearest radar's look
		# is worth filing. Each picture keeps, for every round, who holds it, the nearest such look so
		# far and who hears its seeker; the looks are filed once every ship has had her turn.
		var picture := ThreatManager.picture_key(observer)
		if not filed.has(picture):
			filed[picture] = _RoundLooks.new(weapons.size(), observer.faction)
		var looks: _RoundLooks = filed[picture]
		for i in weapons.size():
			var w := weapons[i]
			if w.faction == observer.faction or w.phase == Weapon.Phase.DEAD:
				continue
			var d_squared := observer.position.distance_squared_to(w.position)
			if d_squared > furthest_squared:
				continue
			var group := group_indices[i]
			var reach := reaches[group]
			var held := reach > 0.0 and d_squared <= reach * reach
			if held and not group_torpedoes[group]:
				reach *= Detection.jam_penalty(observer, w.position)
				held = reach > 0.0 and d_squared <= reach * reach
			# Neither the eye nor an intercept needs the ship to transmit, and a jammer blinds neither.
			var seen := not held and d_squared <= passive[group] * passive[group]
			var heard := radiating[i] == 1 and d_squared <= intercept[group] * intercept[group]
			if not held and not seen and not heard:
				continue
			if Detection.terrain_hides_weapon(observer, w):
				continue
			if held and not group_torpedoes[group] and d_squared > QUIET_SEEKER_NM * QUIET_SEEKER_NM:
				if looks.holders[i] == null:
					looks.holders[i] = threat_manager.holders(observer.faction, w, now)
				(looks.holders[i] as Array).append(observer)
				if d_squared < looks.nearest[i]:
					looks.nearest[i] = d_squared
					looks.who[i] = observer
				if heard and looks.ears[i] == null:
					looks.ears[i] = observer
				if track_manager != null and w.time_alive_s <= 3.0:
					track_manager.observe_hostile_launch(observer, w, now)
				continue
			threat_manager.mark_detected(observer.faction, w, now, observer,
				_weapon_measurement(observer, w, sqrt(d_squared), group_altitudes[group], group_torpedoes[group], held, seen, heard, sonar_accuracy, esm_accuracy, esm_root >= 0.0))
			if track_manager != null and (held or seen):
				track_manager.observe_hostile_launch(observer, w, now)
	for picture: String in filed:
		var looks: _RoundLooks = filed[picture]
		for i in weapons.size():
			if looks.who[i] == null:
				continue
			var by: Unit = looks.who[i]
			var m := _weapon_measurement(by, weapons[i], sqrt(looks.nearest[i]), group_altitudes[group_indices[i]], false, true, false, looks.ears[i] != null, 0.0, 0.0, false)
			threat_manager.mark_detected(looks.faction, weapons[i], now, by, m)


## One picture's looks at the rounds of a cycle, by the round's place in the cycle's list.
class _RoundLooks:
	var faction := ""
	var nearest := PackedFloat64Array()
	var who: Array = []
	var ears: Array = []
	var holders: Array = []

	func _init(count: int, side: String) -> void:
		faction = side
		nearest.resize(count)
		nearest.fill(INF)
		for list: Array in [who, ears, holders]:
			list.resize(count)


## What this observer's set measured of one round, for ThreatReport.observe. GAMEPLAY_ESTIMATE.
const RADAR_ROUND_ERROR_NM := 0.1
const RADAR_ROUND_ERROR_PER_NM := 0.002
const SIGHTED_ROUND_ERROR_NM := 0.2
## An intercept is this strong only from a seeker this close.
const STRONG_SEEKER_NM := 3.0
## GAMEPLAY_ESTIMATE: a torpedo's screws inside this are loud enough to be taken as close.
const LOUD_TORPEDO_NM := 3.0
## Inside this a set hears a radar seeker, or the radar lighting its own ship up, whatever its
## bearing. Hearing nothing there is itself a sign: the seeker is not a radar.
const QUIET_SEEKER_NM := 5.0


static func _weapon_measurement(observer: Unit, w: Weapon, d: float, altitude: float, torpedo: bool, held: bool, seen: bool, heard: bool, sonar_accuracy: float, esm_accuracy: float, listening: bool) -> Dictionary:
	var m := {}
	if torpedo:
		m = _line(observer, w, "sonar", sonar_accuracy)
		m["close"] = d <= LOUD_TORPEDO_NM
	elif held:
		m = {"source": "radar", "position": w.position, "error_nm": RADAR_ROUND_ERROR_NM + RADAR_ROUND_ERROR_PER_NM * d,
			"altitude_m": w.spec.altitude_m if altitude < 0.0 else altitude}
	elif seen:
		m = {"source": "visual", "position": w.position, "error_nm": SIGHTED_ROUND_ERROR_NM,
			"altitude_m": w.spec.altitude_m if altitude < 0.0 else altitude}
	else:
		m = _line(observer, w, "esm", esm_accuracy)
		m["close"] = d <= STRONG_SEEKER_NM
	if torpedo:
		return m
	if heard:
		m["heard"] = true
		m["type_name"] = w.spec.compact_name()
		m["cue"] = "radar"
	elif listening and d <= QUIET_SEEKER_NM:
		# A round riding someone else's illumination sends nothing, but the ship lit up hears the beam.
		var lit := w.spec.requires_radar_support() and w.shooter != null and w.shooter.radar_emitting() \
				and w.target_track != null and w.target_track.truth == observer
		m["cue"] = "radar" if lit else "quiet"
	return m


## A bearing with the set's own steady error on this round. The error is worked from who is
## listening to what, never drawn: a saved engagement and its replay hear the same line.
static func _line(observer: Unit, w: Weapon, source: String, accuracy: float) -> Dictionary:
	var mixed := (w.id * 73856093) ^ (observer.id * 19349663)
	var error := (float(mixed & 0xffff) / 65535.0 * 2.0 - 1.0) * accuracy
	return {"source": source, "origin": observer.position, "accuracy_deg": accuracy,
		"bearing_deg": fposmod(Geo.bearing_deg(observer.position, w.position) + error, 360.0)}
