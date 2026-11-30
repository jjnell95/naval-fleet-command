class_name Damage
## Damage application. The hull is a pool; on top of it a hit can knock out propulsion, sensors or
## weapons, which is usually what actually takes a ship out of the fight. All values here are
## GAMEPLAY tuning, not a survivability model.
##
## A hit is also where a fight for the ship begins rather than ends. A missile brings its warhead
## and its unspent fuel inboard and usually starts a fire; a torpedo under the keel lets the sea in.
## Both keep costing hull until the damage-control parties win or lose:
##
## * Fire grows on its own and is beaten back by damage control, both in proportion to its size.
##   Above a critical level of damage control it dies away; below it, it grows. It burns hull the
##   whole time, and a burning ship's crew gets weaker, so a sound ship contains a single hit while
##   a crippled one can be lost an hour after the missile that started it.
## * Flooding is pumped and shored down, and runs away only when damage control has collapsed. Water
##   aboard also slows the ship.
## * Damage control is stronger in a bigger ship, weaker in a badly hurt one, split when it has fire
##   and flooding at once, and takes a few minutes to organise after the hit. Each hit also draws
##   its own fortune: a fire main cut or intact, a space reachable or not. A consort alongside lends
##   hoses and pumps.
## * Knocked-out systems are only worked on once the ship is safe: fire and flooding come first.
##
## Shapes after public damage-control history (Stark 1987, Sheffield 1982, Moskva 2022) in the
## most general sense; every constant is GAMEPLAY_ESTIMATE.

const COMPONENT_HIT_SCALE := 1.6  # chance of a subsystem hit, per fraction of hull lost
const COMPONENT_LOSS_SCALE := 1.3  # how hard that subsystem is knocked about

## Damage control. Crews restore knocked-out subsystems over time, but a jury-rigged repair at
## sea never gets a system back to new, and the hull itself is not patched. GAMEPLAY_ESTIMATE.
const REPAIR_RATE_PER_S := 1.0 / 1500.0  # a subsystem climbs from 0 to the cap in ~25 minutes
const REPAIR_CAP := 0.85

## Fire. Per second, intensity f in [0, 1]: df = (SPREAD - FIGHT * dc) * f. Critical dc is 0.375.
const FIRE_SPREAD := 0.0015
const FIRE_FIGHT := 0.004
const FIRE_BURN := 0.00012  # fraction of full hull lost per second at intensity 1
const FIRE_SYSTEM_WEAR := 0.00015  # a burning ship loses systems as well as hull
const FIRE_OUT_BELOW := 0.02
## Flooding. Per second, severity w in [0, 1]: dw = PROGRESS * w - CONTROL * dc.
const FLOOD_PROGRESS := 0.0003
const FLOOD_CONTROL := 0.0009
const FLOOD_SINK := 0.0002  # fraction of full hull lost per second at severity 1
const FLOOD_SPEED_LOSS := 0.4  # full flooding costs this fraction of top speed
const FLOOD_OUT_BELOW := 0.02
## Damage-control capacity.
const DC_ORGANISE_S := 480.0  # time for the parties to reach full effect after a hit
const DC_EARLY := 0.65  # effect straight after the hit
const DC_SPLIT := 0.75  # each casualty gets this share when a ship has both
const DC_CONDITION_FLOOR := 0.35  # most of a crew survives a hit that wrecks half the hull
const DC_FORTUNE_MIN := 0.55  # per-hit draw on how well the fight can go
const DC_FORTUNE_MAX := 1.2
const ASSIST_RANGE_NM := 1.0
const ASSIST_BONUS := 0.35  # per consort alongside, up to two
## How likely each kind of hit is to start a fire or let water in, and how badly.
const FIRE_CHANCE := {"asm": 0.45, "gun": 0.15, "sam": 0.2, "torpedo": 0.1}
const FLOOD_CHANCE := {"asm": 0.25, "gun": 0.05, "sam": 0.05, "torpedo": 0.95}

static var rng := RandomNumberGenerator.new()


## Damage-control tick for every living unit. Aircraft carry no repair parties. Returns the
## casualty events this tick produced, as {unit, event}, for the simulation to report: `fire`,
## `fire_out`, `flooding_controlled`, `lost` (sunk by fire or flooding).
static func tick(units: Array, dt: float) -> Array:
	var events: Array = []
	for u: Unit in units:
		if not u.alive or u.is_aircraft():
			continue
		if u.fire > 0.0 or u.flooding > 0.0:
			_fight_casualties(u, units, dt, events)
			if not u.alive:
				continue
		if u.fire > 0.0 or u.flooding > 0.0:
			continue  # every hand is on the fire or the pumps; systems wait
		for name in Unit.COMPONENTS:
			var v := u.component(name)
			if v < REPAIR_CAP:
				u.components[name] = minf(v + REPAIR_RATE_PER_S * dt, REPAIR_CAP)
	return events


static func _fight_casualties(u: Unit, units: Array, dt: float, events: Array) -> void:
	u.casualty_time_s += dt
	var dc := damage_control(u, units)
	var both := u.fire > 0.0 and u.flooding > 0.0
	var share := DC_SPLIT if both else 1.0
	var hull := maxf(u.spec.health, 1.0)
	if u.fire > 0.0:
		u.fire = clampf(u.fire + (FIRE_SPREAD - FIRE_FIGHT * dc * share) * u.fire * dt, 0.0, 1.0)
		u.health -= FIRE_BURN * u.fire * hull * dt
		var which: String = Unit.COMPONENTS[rng.randi() % Unit.COMPONENTS.size()]
		u.components[which] = maxf(u.component(which) - FIRE_SYSTEM_WEAR * u.fire * dt, 0.0)
		if u.fire < FIRE_OUT_BELOW:
			u.fire = 0.0
			events.append({"unit": u, "event": "fire_out"})
	if u.flooding > 0.0:
		u.flooding = clampf(u.flooding + (FLOOD_PROGRESS * u.flooding - FLOOD_CONTROL * dc * share) * dt, 0.0, 1.0)
		u.health -= FLOOD_SINK * u.flooding * hull * dt
		if u.flooding < FLOOD_OUT_BELOW:
			u.flooding = 0.0
			events.append({"unit": u, "event": "flooding_controlled"})
	if u.fire <= 0.0 and u.flooding <= 0.0:
		u.casualty_time_s = 0.0
	u.ordered_speed_kn = minf(u.ordered_speed_kn, u.effective_max_speed())
	if u.health <= 0.0:
		_sink(u)
		events.append({"unit": u, "event": "lost"})


## How hard this ship's crew can fight fire and flooding right now, before splitting the effort.
static func damage_control(u: Unit, units: Array = []) -> float:
	var crew := clampf(sqrt(maxf(u.spec.health, 1.0) / 100.0), 0.6, 1.4)
	var condition := lerpf(DC_CONDITION_FLOOR, 1.0, clampf(health_fraction(u) * 1.3, 0.0, 1.0))
	var organised := lerpf(DC_EARLY, 1.0, clampf(u.casualty_time_s / DC_ORGANISE_S, 0.0, 1.0))
	var assist := 0.0
	for other: Unit in units:
		if other == u or not other.alive or other.faction != u.faction or other.spec.domain != "surface":
			continue
		if other.position.distance_to(u.position) <= ASSIST_RANGE_NM:
			assist = minf(assist + ASSIST_BONUS, ASSIST_BONUS * 2.0)
	return crew * condition * organised * u.dc_fortune + assist


## True when any subsystem is being worked on right now.
static func repairing(u: Unit) -> bool:
	if not u.alive or u.is_aircraft():
		return false
	if u.fire > 0.0 or u.flooding > 0.0:
		return true
	for name in Unit.COMPONENTS:
		if u.component(name) < REPAIR_CAP:
			return true
	return false


## Applies damage and returns true if the unit was destroyed by this hit. `kind` is the attacking
## weapon's type (asm, gun, torpedo...) and decides whether the hit starts a fire or lets water in;
## `attacker` is the firing faction, remembered so a ship that later sinks is credited to it.
static func apply(target: Unit, amount: float, kind := "", attacker := "") -> bool:
	if not target.alive:
		return false
	var fraction := amount / maxf(target.spec.health, 1.0)
	target.health = maxf(target.health - amount, 0.0)
	if attacker != "":
		target.last_attacker = attacker
	if target.health > 0.0 and rng.randf() < clampf(fraction * COMPONENT_HIT_SCALE, 0.0, 0.95):
		var which: String = Unit.COMPONENTS[rng.randi() % Unit.COMPONENTS.size()]
		var loss := clampf(fraction * COMPONENT_LOSS_SCALE * rng.randf_range(0.5, 1.5), 0.0, 1.0)
		target.components[which] = clampf(target.component(which) - loss, 0.0, 1.0)
	if target.health > 0.0 and kind != "" and target.needs_sea_room():
		_start_casualties(target, fraction, kind)
	target.ordered_speed_kn = minf(target.ordered_speed_kn, target.effective_max_speed())
	if target.health <= 0.0:
		_sink(target)
		return true
	return false


## --- Aircraft ----------------------------------------------------------------------------------
## An airframe has no hull to wear down and no damage-control parties. A guided round that hits one
## is a single draw among three outcomes (apply_air_hit): DAMAGED, flyable with one system
## degraded; MISSION KILL, weapons or sensors out and good only for getting home; or shot down.
## The weights follow the weapon's damage to an airframe (WeaponSpec.damage_to_airframe) against
## the airframe's strength (its `health`): a big area-defence missile destroys most of what it
## hits, an air-to-air missile or a short-range one cripples more than it kills, and a small drone
## does not survive anything. All GAMEPLAY_ESTIMATE.

## apply_air_hit's answer for a destroyed aircraft; its other answers are Unit.AirDamage states.
const AIR_SHOT_DOWN := -1
## The chance a hit destroys a sound airframe: AIR_KILL_AT_PARITY where the weapon's damage equals
## the airframe's strength, AIR_KILL_SLOPE more for each further multiple of it, kept within
## AIR_KILL_RANGE.
const AIR_KILL_AT_PARITY := 0.35
const AIR_KILL_SLOPE := 0.4
const AIR_KILL_RANGE := Vector2(0.15, 0.85)
## Of the hits that do not destroy it, the share that are mission kills, on the same scale.
const AIR_MISSION_KILL_AT_PARITY := 0.5
const AIR_MISSION_KILL_SLOPE := 0.3
const AIR_MISSION_KILL_RANGE := Vector2(0.3, 0.8)
## An airframe already hit has less left to lose: this much more chance of being destroyed by the
## next pass, and never less than a mission kill from it.
const AIR_KILL_MORE_DAMAGED := 0.2
const AIR_KILL_MORE_MISSION_KILLED := 0.4
## The strength an airframe shows in each state, for the read-outs and the other side's assessment,
## and where gunfire's wearing-down crosses into each (grade_air_health).
const AIR_HEALTH_DAMAGED := 0.65
const AIR_HEALTH_MISSION_KILL := 0.3
const AIR_HEALTH_HIT_AGAIN := 0.15
## DAMAGED leaves one system of the three somewhere in this band. MISSION KILL puts the weapons or
## the sensors out and leaves the engines at AIR_MISSION_KILL_PROPULSION.
const AIR_DAMAGED_SYSTEM := Vector2(0.5, 0.8)
const AIR_MISSION_KILL_PROPULSION := 0.7
const AIR_MISSION_KILL_SENSORS := 0.1


## The odds of each outcome for a guided round's hit on this aircraft as it now is:
## {shot_down, mission_kill, damaged}, summing to one.
static func air_hit_odds(target: Unit, spec: WeaponSpec) -> Dictionary:
	if target.spec.air_class() == "small":
		return {"shot_down": 1.0, "mission_kill": 0.0, "damaged": 0.0}
	var weight := spec.damage_to_airframe() / maxf(target.spec.health, 1.0) - 1.0
	var down := clampf(AIR_KILL_AT_PARITY + AIR_KILL_SLOPE * weight, AIR_KILL_RANGE.x, AIR_KILL_RANGE.y)
	var crippled := clampf(AIR_MISSION_KILL_AT_PARITY + AIR_MISSION_KILL_SLOPE * weight, AIR_MISSION_KILL_RANGE.x, AIR_MISSION_KILL_RANGE.y)
	match target.air_damage:
		Unit.AirDamage.DAMAGED:
			down = minf(down + AIR_KILL_MORE_DAMAGED, 0.95)
			crippled = 1.0
		Unit.AirDamage.MISSION_KILL:
			down = minf(down + AIR_KILL_MORE_MISSION_KILLED, 0.95)
			crippled = 1.0
	return {"shot_down": down, "mission_kill": (1.0 - down) * crippled, "damaged": (1.0 - down) * (1.0 - crippled)}


## One guided round's hit on an aircraft: draws the outcome (air_hit_odds), applies it and returns
## it: AIR_SHOT_DOWN, or the Unit.AirDamage state the aircraft is left in.
static func apply_air_hit(target: Unit, spec: WeaponSpec, attacker := "") -> int:
	if not target.alive:
		return AIR_SHOT_DOWN
	if attacker != "":
		target.last_attacker = attacker
	var odds := air_hit_odds(target, spec)
	var draw := rng.randf()
	if draw < float(odds["shot_down"]):
		_sink(target)
		return AIR_SHOT_DOWN
	var full := maxf(target.spec.health, 1.0)
	if draw < float(odds["shot_down"]) + float(odds["mission_kill"]):
		# Hit again as a mission kill, it loses whichever of the two it still had.
		var again := target.air_damage == Unit.AirDamage.MISSION_KILL
		var weapons_out := again or rng.randf() < 0.5
		var sensors_out := again or not weapons_out
		if weapons_out:
			target.components["weapons"] = 0.0
		if sensors_out:
			target.components["sensors"] = minf(target.component("sensors"), AIR_MISSION_KILL_SENSORS)
		target.components["propulsion"] = minf(target.component("propulsion"), AIR_MISSION_KILL_PROPULSION)
		target.health = minf(target.health, full * (AIR_HEALTH_HIT_AGAIN if again else AIR_HEALTH_MISSION_KILL))
		target.air_damage = Unit.AirDamage.MISSION_KILL
	else:
		var which: String = Unit.COMPONENTS[rng.randi() % Unit.COMPONENTS.size()]
		target.components[which] = minf(target.component(which), rng.randf_range(AIR_DAMAGED_SYSTEM.x, AIR_DAMAGED_SYSTEM.y))
		target.health = minf(target.health, full * AIR_HEALTH_DAMAGED)
		target.air_damage = Unit.AirDamage.DAMAGED
	target.ordered_speed_kn = minf(target.ordered_speed_kn, target.effective_max_speed())
	return target.air_damage


## Gunfire and close-in bursts still wear an airframe down a shell at a time (apply). This raises
## its state to match once the strength left crosses the line for each; it never lowers it.
static func grade_air_health(target: Unit) -> void:
	var left := health_fraction(target)
	var state := Unit.AirDamage.NONE
	if left <= AIR_HEALTH_MISSION_KILL:
		state = Unit.AirDamage.MISSION_KILL
	elif left <= AIR_HEALTH_DAMAGED:
		state = Unit.AirDamage.DAMAGED
	if state > target.air_damage:
		target.air_damage = state


## An aircraft's state in words, for the read-outs and the radio.
static func air_damage_text(u: Unit) -> String:
	match u.air_damage:
		Unit.AirDamage.DAMAGED:
			return "DAMAGED"
		Unit.AirDamage.MISSION_KILL:
			return "MISSION KILL"
	return ""


static func _start_casualties(target: Unit, fraction: float, kind: String) -> void:
	var started := false
	# A submarine has little to burn outside a pressure hull that is already flooding.
	if not target.is_submarine() and rng.randf() < clampf(float(FIRE_CHANCE.get(kind, 0.0)) + fraction * 0.8, 0.0, 0.95):
		target.fire = clampf(target.fire + 0.12 + fraction * rng.randf_range(0.4, 1.1), 0.0, 1.0)
		started = true
	if rng.randf() < clampf(float(FLOOD_CHANCE.get(kind, 0.0)) + fraction * 0.5, 0.0, 0.98):
		var base := 0.35 if kind == "torpedo" else 0.05
		target.flooding = clampf(target.flooding + base + fraction * rng.randf_range(0.3, 0.9), 0.0, 1.0)
		started = true
	if started:
		target.casualty_time_s = 0.0  # a fresh hit disorganises the parties again
		target.dc_fortune = rng.randf_range(DC_FORTUNE_MIN, DC_FORTUNE_MAX)


static func _sink(target: Unit) -> void:
	target.health = 0.0
	target.prism_guard_armed = false
	target.alive = false
	target.speed_kn = 0.0
	target.ordered_speed_kn = 0.0
	target.waypoints.clear()
	target.radar_on = false
	target.active_sonar_on = false
	target.fire = 0.0
	target.flooding = 0.0


static func health_fraction(u: Unit) -> float:
	if u.spec.health <= 0.0:
		return 0.0
	return clampf(u.health / u.spec.health, 0.0, 1.0)


## Subsystems that are meaningfully degraded, for the unit panel.
static func damage_report(u: Unit) -> String:
	var parts := PackedStringArray()
	if u.fire > 0.0:
		parts.append("FIRE %d%%" % int(round(u.fire * 100.0)))
	if u.flooding > 0.0:
		parts.append("FLOODING %d%%" % int(round(u.flooding * 100.0)))
	for name in Unit.COMPONENTS:
		var v := u.component(name)
		if v < 0.99:
			parts.append("%s %d%%" % [name, int(round(v * 100.0))])
	return ", ".join(parts) if not parts.is_empty() else "all systems"


## Whether the fire aboard is past the point the crew can put it out on their own right now.
static func fire_out_of_control(u: Unit, units: Array = []) -> bool:
	if u.fire <= 0.0:
		return false
	var share := DC_SPLIT if u.flooding > 0.0 else 1.0
	return FIRE_SPREAD > FIRE_FIGHT * damage_control(u, units) * share


static func condition_text(u: Unit) -> String:
	if not u.alive:
		return "DESTROYED"
	if u.is_aircraft() and u.air_damage != Unit.AirDamage.NONE:
		return air_damage_text(u)
	var f := health_fraction(u)
	if f > 0.85:
		return "OPERATIONAL"
	if f > 0.55:
		return "LIGHT DAMAGE"
	if f > 0.25:
		return "HEAVY DAMAGE"
	return "CRITICAL"
