extends RefCounted
## Standalone damage-control timing. Exercise the real tick with a fixed
## roster so that two revisions can compare the same fires and losses.

const ROUNDS := 12
const HULLS := 1000
const AIRCRAFT := 1860


func run() -> int:
	for sample in [[0, "spread"], [1, "spread"], [3, "spread"], [9, "spread"],
			[36, "mixed"], [96, "spread"], [96, "crowded"]]:
		var units := _roster(sample[0], sample[1])
		var elapsed := PackedInt64Array()
		var events := []
		Damage.rng.seed = 31
		for i in ROUNDS + 2:
			var started := Time.get_ticks_usec()
			var changes := Damage.tick(units, SimClock.TICK_DT)
			var cost := Time.get_ticks_usec() - started
			if i >= 2:
				elapsed.append(cost)
			for event: Dictionary in changes:
				events.append([event.unit.id, event.event])
		elapsed.sort()
		var middle := (elapsed[ROUNDS / 2 - 1] + elapsed[ROUNDS / 2]) / 2000.0
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(var_to_bytes([events, Damage.rng.state]))
		for u: Unit in units:
			hash.update(var_to_bytes([u.id, u.alive, u.health, u.flooding, u.fire,
				u.casualty_time_s, u.dc_fortune, u.components, u.radar_on, u.speed_kn]))
		print(JSON.stringify({"ships": HULLS, "aircraft": AIRCRAFT, "damaged_at_start": sample[0],
			"layout": sample[1], "median_ms": middle, "steps_us": elapsed, "digest": hash.finish().hex_encode()}))
	return 0


func _roster(hurt: int, layout: String) -> Array[Unit]:
	var ship := PlatformSpec.new()
	ship.domain = "surface"
	ship.health = 100.0
	var air := PlatformSpec.new()
	air.domain = "air"
	air.health = 100.0
	var units: Array[Unit] = []
	for i in HULLS + AIRCRAFT:
		var u := Unit.new()
		u.id = i + 1
		u.spec = ship if i < HULLS else air
		u.health = u.spec.health
		u.faction = "RED" if i % 3 == 1 else "BLUE"
		match layout:
			"spread": u.position = Vector2((i * 149) % 41, floorf(i / 41.0)) * 9.8
			"crowded": u.position = Vector2(i % 50, i / 50.0) * .02
			"mixed": u.position = Vector2((i * 127) % 99, (i * 169) % 101) * .17
		# Place exactly 'hurt' casualties throughout the roster. Some
		# may go down before a neighbour's turn on this very tick.
		if i < HULLS and floori(i * hurt / float(HULLS)) != floori((i + 1) * hurt / float(HULLS)):
			u.fire = .28 if i % 5 else .6
			u.flooding = .40 if i % 2 else 0.0
			if i % 11 == 0:
				u.health = .00001
			if i % 7 == 0:
				u.components["propulsion"] = .64
			u.dc_fortune = .8
		units.append(u)
	return units
