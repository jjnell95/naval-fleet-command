extends "res://tests/command_case.gd"
## What the 3D view and the speakers make of combat: hits and losses in the air, missiles coming
## down on what they were fired at, a vertical launch, the Action camera's shots, and the calls that
## go with them. Presentation only; nothing here may move the simulation.

const ENV := {"visibility_nm": 10.0}


# --- Fixtures ------------------------------------------------------------------------------

func _unit(pid: String, faction: String, pos: Vector2, id: int) -> Unit:
	var u := Unit.new()
	u.id = id
	u.spec = DataDB.platform(pid)
	u.faction = faction
	u.callsign = "%s %d" % [pid, id]
	u.position = pos
	u.health = u.spec.health
	return u


func _jet(faction: String, pos: Vector2, id: int, altitude := 6000.0) -> Unit:
	var u := _unit("cw90_f14a", faction, pos, id)
	u.flight_state = Unit.FlightState.AIRBORNE
	u.altitude_m = altitude
	u.heading_deg = 90.0
	u.speed_kn = 480.0
	return u


## A live 3D pane over a hand-built plot, with the hook on the first unit.
func _pane(units: Array) -> Dictionary:
	var saved := {"env": Detection.environment, "paused": SimClock.paused, "time": SimClock.sim_time, "accum": SimClock._accum}
	Detection.environment = ENV
	SimClock.paused = false
	SimClock._accum = 0.0
	var sim := Simulation.new()
	sim.unit_manager = UnitManager.new()
	sim.track_manager = TrackManager.new()
	sim.weapon_manager = WeaponManager.new()
	for u: Unit in units:
		var id := u.id
		sim.unit_manager.add_unit(u)
		u.id = id
	var map := TacticalMap.new()
	map.simulation = sim
	map.unit_manager = sim.unit_manager
	map.track_manager = sim.track_manager
	var view := WorldView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(640, 360)
	view.map = map
	view.simulation = sim
	map.selected = [units[0]] as Array[Unit]
	view._process(0.016)
	view._process(0.016)
	return {"view": view, "map": map, "sim": sim, "saved": saved}


func _drop(f: Dictionary) -> void:
	var view: WorldView = f.view
	view.get_parent().remove_child(view)
	view.free()
	(f.map as Node).free()
	var sim: Simulation = f.sim
	sim.unit_manager.free()
	sim.track_manager.free()
	sim.weapon_manager.free()
	sim.free()
	Detection.environment = f.saved.env
	SimClock.paused = f.saved.paused
	SimClock.sim_time = f.saved.time
	SimClock._accum = f.saved.accum


## One simulation tick of straight flight, drawn as four frames.
func _fly(f: Dictionary, u: Unit, ticks: int) -> void:
	for i in ticks:
		SimClock.sim_time += SimClock.TICK_DT
		if u.alive:
			u.position += Geo.heading_to_vector(u.heading_deg) * u.speed_kn / 3600.0 * SimClock.TICK_DT
		for frame in 4:
			(f.view as WorldView)._process(SimClock.TICK_DT / 4.0)


func _track(sim: Simulation, u: Unit, at: Vector2, domain: String) -> Track:
	var t := Track.new()
	t.id = "T1009"
	t.owner_faction = "BLUE"
	t.truth = u
	t.position = at
	t.status = Track.Status.ACTIVE
	t.domain = domain
	t.identity = "HOSTILE"
	sim.track_manager._tracks["BLUE"] = [t]
	return t


## Every particle burst now running, by the finish it wears.
func _bursts(fx: WorldEffects, material: Material) -> Array:
	return fx._busy.filter(func(p: CPUParticles3D) -> bool: return p.material_override == material)


func _model(view: WorldView, u: Unit) -> Vector3:
	return (view._scene._records["u:%d" % u.id].root as Node3D).position


func _destroy(view: WorldView, u: Unit) -> void:
	u.alive = false
	u.health = 0.0
	view.add_effect(u.position, "hit", true, -1.0, u)
	view.add_effect(u.position, "destroyed", true, -1.0, u)


# --- observer-1: hits and losses in the air ------------------------------------------------

func test_a_hit_on_a_jet_bursts_at_the_jet_and_stays_with_it_in_the_tether() -> void:
	var jet := _jet("BLUE", Vector2.ZERO, 31)
	var f := _pane([jet])
	var view: WorldView = f.view
	var fx := view._scene.effects
	view.add_effect(jet.position, "hit", true, -1.0, jet)
	assert_true(not fx._flashes.is_empty())
	for flash: Dictionary in fx._flashes:
		assert_near(float(flash.h), 6000.0, 30.0, "the flash is at the aircraft, not on the sea under it")
	assert_true(fx.splashes.patches.is_empty(), "nothing splashes in the sea six kilometres down")
	_fly(f, jet, 1)
	var cam := view._scene.camera
	for flash: Dictionary in fx._flashes:
		assert_true(cam.is_position_in_frustum((flash.node as Node3D).position), "the flash is in the tether's frame a quarter second later")
	_fly(f, jet, 3)
	var fireballs := _bursts(fx, fx._hot_material)
	assert_true(not fireballs.is_empty())
	for p: CPUParticles3D in fireballs:
		assert_true(p.position.distance_to(_model(view, jet)) < 40.0, "the fireball has flown on with the jet, %.0f m from it" % p.position.distance_to(_model(view, jet)))
		assert_true(cam.is_position_in_frustum(p.position), "and is still in the frame a second later")
	assert_true(fx.trail_count() > 0, "the jet trails smoke")
	for p: CPUParticles3D in _bursts(fx, fx._smoke_material):
		assert_true(p.lifetime < 15.0, "no standing column of ship's smoke")
	_fly(f, jet, 60)
	_fly(f, jet, 100)
	assert_eq(fx.trail_count(), 0, "a jet that flies on stops smoking")
	_drop(f)


func test_a_jet_shot_down_falls_burning_with_a_trail_behind_it() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2(3, 0), 5)
	var jet := _jet("BLUE", Vector2.ZERO, 32)
	var f := _pane([jet, ship])
	var view: WorldView = f.view
	var fx := view._scene.effects
	_destroy(view, jet)
	_fly(f, jet, 8)
	assert_true(view._scene.is_dying("u:32"), "it falls")
	assert_true(fx.splashes.patches.is_empty())
	var model := _model(view, jet)
	assert_true(model.y < 5990.0 and model.y > 1000.0, "it is on the way down")
	for p: CPUParticles3D in _bursts(fx, fx._hot_material):
		assert_true(p.position.distance_to(model) < 60.0, "the fire falls with it")
	assert_eq(fx.trail_count(), 1, "one trail")
	var trail: Dictionary = fx._trails.values()[0]
	assert_true((trail.pts as PackedVector4Array).size() >= 2 and trail.pts[0].z > trail.pts[-1].z + 50.0, "leading down from where it was hit")
	assert_true(trail.get("soot", false), "in black smoke, not a missile's white")
	_fly(f, jet, 60)
	assert_true(not view._scene.has_record("u:32"), "it has gone in")
	assert_eq(fx.splashes.patches.size(), 1, "with one splash, where it met the sea")
	_drop(f)


func test_a_helicopter_lost_low_over_the_water_goes_straight_in() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2(1, 0), 5)
	var helo := _jet("BLUE", Vector2.ZERO, 35, 20.0)
	var f := _pane([ship, helo])
	var view: WorldView = f.view
	_destroy(view, helo)
	assert_true(view._scene.effects.splashes.patches.is_empty())
	_fly(f, helo, 14)
	assert_eq(view._scene.effects.splashes.patches.size(), 1, "twenty metres is not a twelve-second fall")
	_drop(f)


func test_action_shows_a_jet_lost_out_of_sight_of_the_tether() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO, 5)
	var jet := _jet("BLUE", Vector2(120, 0), 33, 9000.0)
	var f := _pane([ship, jet])
	var view: WorldView = f.view
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	_destroy(view, jet)
	for i in 6:
		_fly(f, jet, 2)
		assert_eq(view.rig.action().get("kind", ""), "destroyed")
		assert_true(view._scene.has_record("u:33"), "the falling jet is drawn")
		var at := _model(view, jet)
		var cam := view._scene.camera
		assert_true(cam.is_position_in_frustum(at), "it stays in the shot as it falls")
		assert_true(cam.position.distance_to(at) < 400.0, "from close enough to see an aircraft")
	_drop(f)


func test_a_plotted_aircraft_is_hit_at_its_plotted_height() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO, 5)
	var red := _jet("RED", Vector2(60, 0), 34, 9100.0)
	var f := _pane([ship, red])
	var view: WorldView = f.view
	var t := _track(f.sim, red, Vector2(60.4, 0.2), "air")
	view.add_effect(red.position, "hit", false, -1.0, red)
	for flash: Dictionary in view._scene.effects._flashes:
		assert_near(float(flash.h), WorldPresentation.PLOTTED_AIR_HEIGHT_M, 30.0, "with no height on the plot the burst is where the marker is, not at the true height")
		assert_eq(flash.nm, t.position)
	view._scene.effects.reset()
	t.altitude_m = 7000.0
	view.add_effect(red.position, "destroyed", false, -1.0, red)
	for flash: Dictionary in view._scene.effects._flashes:
		assert_near(float(flash.h), 7000.0, 30.0, "a measured height is used")
	_fly(f, ship, 8)
	assert_eq(view._scene.effects.trail_count(), 1, "and its loss leaves a falling trail")
	assert_true(not view._scene.has_record("u:34"), "without drawing the aircraft nobody can see")
	_drop(f)


func test_a_ship_still_burns_on_the_water() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO, 5)
	var f := _pane([ship])
	var view: WorldView = f.view
	var fx := view._scene.effects
	view.add_effect(ship.position, "hit", true, -1.0, ship)
	assert_eq(fx.splashes.patches.size(), 1, "a hit on a hull throws up water")
	assert_near(float(fx._flashes[0].h), 9.0, 0.01)
	assert_true(_bursts(fx, fx._smoke_material).any(func(p: CPUParticles3D) -> bool: return p.lifetime > 15.0), "and stands a column of smoke over it")
	assert_eq(fx.trail_count(), 0)
	_drop(f)


func test_a_shore_battery_is_hit_on_its_ground_and_missiles_come_down_to_it() -> void:
	var main := _open("pacific_02_taiwan_strait.json")
	_window(main)
	var site: Unit = null
	for u: Unit in main.simulation.unit_manager.units:
		if u.spec.domain == "land" and u.faction != main.simulation.player_faction:
			site = u
	var t := _track(main.simulation, site, site.position, "land")
	t.owner_faction = main.simulation.player_faction
	main.simulation.track_manager._tracks = {main.simulation.player_faction: [t]}
	var view := main._world_view
	view.set_camera_mode(WorldView.CAM_ACTION)
	view.add_effect(site.position, "hit", false, -1.0, site)
	view._process(0.016)
	view._process(0.016)
	var fx := view._scene.effects
	fx.reset()
	view.add_effect(site.position, "hit", false, -1.0, site)
	var ground := view._scene.ground_at(WorldPresentation.to_world(site.position, view._origin_nm, 0.0))
	assert_true(ground > 0.0, "the battery stands on land")
	assert_true(float(fx._flashes[0].h) > ground, "the burst is above the ground, not buried in it")
	assert_true(fx.splashes.patches.is_empty(), "and throws up no water")
	var arm := _round("agm88_harm", 60.0, 0.05)
	arm.position = site.position + Vector2(-0.05, 0)
	arm.aim_point = site.position
	var place := view._scene._round_place({}, arm, arm.position, 0.0)
	assert_true(place.z > view._scene.ground_at(WorldPresentation.to_world(arm.position, view._origin_nm, 0.0)), "a missile coming down on it is not drawn underground")
	assert_true(place.z < 1500.0, "nor passing far overhead")
	_close(main)


func test_main_reports_a_lost_aircraft_where_it_is() -> void:
	var main := _open("cold_war_03_carrier.json")
	_window(main)
	var jet: Unit = null
	for u: Unit in main.simulation.unit_manager.units:
		if u.faction == main.simulation.player_faction and u.is_aircraft() and not u.spec.can_hover:
			jet = u
	jet.flight_state = Unit.FlightState.AIRBORNE
	jet.altitude_m = 5000.0
	var view := main._world_view
	view._process(0.016)
	view._scene.effects.reset()
	Damage.apply(jet, 9999.0, "aam", "RED")
	var wm := main.simulation.weapon_manager
	wm.weapon_impact.emit("RED", DataDB.weapon("cw90_aim54a"), jet, true)
	wm.unit_destroyed.emit(jet, "RED")
	assert_true(not view._scene.effects._flashes.is_empty())
	for flash: Dictionary in view._scene.effects._flashes:
		assert_near(float(flash.h), 5000.0, 30.0)
	_close(main)


# --- observer-2: missiles come down on their targets ---------------------------------------

func _round(id: String, fired_nm: float, to_go_nm: float) -> Weapon:
	var w := Weapon.new()
	w.spec = DataDB.weapon(id)
	w.launch_range_nm = fired_nm
	w.launch_altitude_m = w.spec.altitude_m
	w.distance_flown_nm = fired_nm - to_go_nm
	w.position = Vector2(-to_go_nm, 0)
	w.aim_point = Vector2.ZERO
	w.heading_deg = 90.0
	w.time_alive_s = w.distance_flown_nm / w.speed_nm_per_s()
	return w


func test_strike_rounds_come_down_on_what_they_hit() -> void:
	var checked := 0
	DataDB._ensure_loaded()
	for spec: WeaponSpec in DataDB._weapons.values():
		if spec.type != "asm" or not spec.profile in ["ballistic", "high"]:
			continue
		checked += 1
		var fired := minf(120.0, spec.max_range_nm)
		var end := WorldPresentation.weapon_height_m(_round(spec.id, fired, 0.1))
		assert_true(end >= 0.0 and end < 300.0, "%s is drawn at %.0f m with 0.1 nm to go" % [spec.id, end])
		var last := end
		for i in range(2, int(fired * 0.4 / 0.1)):
			var h := WorldPresentation.weapon_height_m(_round(spec.id, fired, i * 0.1))
			assert_true(h >= last - 0.01, "%s only descends over the end of its run" % spec.id)
			last = h
		var top := WorldPresentation.weapon_height_m(_round(spec.id, fired, fired * 0.5))
		assert_true(top > 2500.0 or is_equal_approx(top, spec.altitude_m), "%s still flies high in mid-course" % spec.id)
	assert_true(checked >= 10)


func test_a_high_round_that_loses_its_target_does_not_climb_away_again() -> void:
	for id: String in ["pla_yj21", "cw90_kh22", "agm88_harm"]:
		var w := _round(id, 70.0, 0.5)
		var before := WorldPresentation.weapon_height_m(w)
		w.lost_lock = true
		w.searching_on = true
		w.aim_point = Vector2(40, 0)
		assert_true(WorldPresentation.weapon_height_m(w) <= before + 1.0, "%s searches on low" % id)


func test_the_terminal_dive_is_drawn_only() -> void:
	var w := _round("cw90_kh22", 120.0, 0.1)
	assert_near(w.flight_altitude_m(), 12000.0, 0.01, "what the sensors and the defences see has not changed")


func test_an_intercept_bursts_at_the_drawn_round() -> void:
	# Spec change (observed information): the burst was put at the round's own height. It is put
	# where the report draws it, which is what the commander was looking at.
	for id: String in ["pla_yj21", "pla_df21d", "cw90_kh22", "cw90_harpoon"]:
		for go: float in [40.0, 5.0]:
			var w := _round(id, 55.0, go)
			var r := ThreatReport.exact(w)
			assert_near(WorldPresentation.report_height_m(r), w.flight_altitude_m(), 0.01, "%s with %.0f nm to go" % [id, go])
	var fish := Weapon.new()
	fish.spec = DataDB.weapon("cw90_mk46")
	assert_eq(maxf(WorldPresentation.report_height_m(ThreatReport.exact(fish)), 0.0), 0.0, "a torpedo's end is seen on the surface")


# --- observer-3: the Action camera on an intercept -----------------------------------------

func test_a_low_intercept_fills_a_readable_part_of_the_action_shot() -> void:
	var at := Vector3(0, 0, 40)
	var eye := WorldCamera.watch_station(at, Vector3(0, -1, 60), "intercept")
	var range_m := WorldCamera.to_world(eye, Vector2.ZERO).distance_to(WorldCamera.to_world(at, Vector2.ZERO))
	var width := 2.0 * range_m * tan(deg_to_rad(WorldCamera.FOV_DEG * 0.5))
	# The fireball's largest billow is 26 m at full scale, and an intercept's is drawn at 0.6.
	assert_true(26.0 * 0.6 / width >= 0.03, "the fireball is %.1f%% of the frame" % [100.0 * 26.0 * 0.6 / width])
	var high := WorldCamera.watch_station(Vector3(0, 0, 30000), Vector3(0, -1, 60), "intercept")
	assert_near(Vector2(high.x, high.y).length() * WorldPresentation.NM_TO_M, 1400.0, 0.5, "the big high-altitude burst keeps its distance")


func test_a_close_intercept_is_filmed_with_the_ship_behind_it() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO, 5)
	var f := _pane([ship])
	var view: WorldView = f.view
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	view.add_effect(Vector2(0.6, 0.5), "intercept", true, 40.0)
	view._process(0.016)
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "intercept")
	var cam := view._scene.camera
	assert_true(cam.is_position_in_frustum(WorldPresentation.to_world(Vector2(0.6, 0.5), view._origin_nm, 40.0)))
	assert_true(cam.is_position_in_frustum(_model(view, ship)), "the ship that was saved is in the picture")
	_drop(f)


# --- observer-5: a vertical launch ---------------------------------------------------------

## Fires one round from a ship on the view and draws `seconds` of its flight; returns the trail's
## points and the model's height and distance from the ship at every tick.
func _launch(ship_id: String, weapon: String, seconds: float, step := SimClock.TICK_DT) -> Dictionary:
	var ship := _unit(ship_id, "BLUE", Vector2.ZERO, 5)
	var f := _pane([ship])
	var view: WorldView = f.view
	var sim: Simulation = f.sim
	var w := Weapon.new()
	w.id = 61
	w.spec = DataDB.weapon(weapon)
	w.faction = "BLUE"
	w.shooter = ship
	w.heading_deg = 90.0
	w.aim_point = Vector2(60, 0)
	w.launch_range_nm = 60.0
	sim.weapon_manager.in_flight.append(w)
	var path: Array[Vector2] = []
	while w.time_alive_s < seconds:
		w.time_alive_s += step
		w.distance_flown_nm = w.speed_nm_per_s() * w.time_alive_s
		w.position = Vector2(w.distance_flown_nm, 0)
		SimClock.sim_time += step
		sim.weapon_manager.revision += 1
		view._process(0.05)
		var root: Node3D = view._scene._records["w:61"].root
		path.append(Vector2(Vector2(root.position.x, root.position.z).length(), root.position.y))
	var out := {"path": path, "trail": (view._scene.effects._trails["w:61"].pts as PackedVector4Array).duplicate(), "nose": (view._scene._records["w:61"].root as Node3D).rotation.z}
	sim.weapon_manager.in_flight.clear()
	_drop(f)
	return out


func test_a_tomahawk_climbs_out_of_its_cell_and_then_settles_low() -> void:
	var run := _launch("usn_ddg_burke_iii", "tomahawk_block_v", 14.0)
	var path: Array = run.path
	assert_true(path[2].y > 40.0, "three quarters of a second out it is climbing, %.0f m up" % path[2].y)
	assert_true(path[2].x < path[2].y + 60.0, "more up than out")
	var top := 0.0
	for p: Vector2 in path:
		top = maxf(top, p.y)
	assert_true(top > 80.0 and top < 200.0, "it tops out about a hundred metres up")
	assert_near(path[-1].y, 15.0, 1.0, "then it is down at its cruise height")
	for i in range(1, path.size()):
		assert_true(absf(path[i].y - path[i - 1].y) < 40.0, "with no jump on the way")
		assert_true(path[i].x >= path[i - 1].x, "always outward")
	var above := 0
	for p: Vector4 in run.trail:
		if p.z > 60.0:
			above += 1
	assert_true(above >= 2, "and its smoke climbs with it")


func test_a_vertical_launch_first_seen_late_still_has_its_climb_in_smoke() -> void:
	SimClock.set_speed_index(2)
	var run := _launch("usn_ddg_burke_iii", "tomahawk_block_v", 3.0, 3.0)
	SimClock.set_speed_index(0)
	var trail: PackedVector4Array = run.trail
	assert_true(trail[0].z < 40.0, "the smoke starts at the ship")
	var climbed := false
	for p: Vector4 in trail:
		climbed = climbed or (p.z > 60.0 and p.x * WorldPresentation.NM_TO_M < 300.0)
	assert_true(climbed, "and goes up before it goes out")


func test_a_canister_round_leaves_flat() -> void:
	var run := _launch("cw90_perry", "cw90_harpoon", 3.0)
	for p: Vector2 in run.path:
		assert_true(p.y < 40.0, "a Harpoon from its canister does not climb like a cell-launched round")


# --- observer-6: pausing on a shot ---------------------------------------------------------

func test_a_paused_clock_holds_the_action_shot() -> void:
	var ship := _unit("cw90_ticonderoga", "BLUE", Vector2.ZERO, 5)
	var f := _pane([ship])
	var view: WorldView = f.view
	view.set_camera_mode(WorldView.CAM_ACTION)
	view._process(0.016)
	view.add_effect(ship.position, "hit", true, -1.0, ship)
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "hit")
	SimClock.paused = true
	for i in 80:
		view._process(0.25)
	assert_eq(view.rig.action().get("kind", ""), "hit", "twenty seconds into the pause the hit is still on screen")
	view.set_camera_mode(WorldView.CAM_TETHER)
	view._process(0.016)
	assert_true(view.rig.action().is_empty(), "changing the camera still leaves it")
	view.set_camera_mode(WorldView.CAM_ACTION)
	view.add_effect(ship.position, "hit", true, -1.0, ship)
	view._process(0.016)
	assert_eq(view.rig.action().get("kind", ""), "hit", "and Action chosen during the pause still shows an event")
	SimClock.paused = false
	for i in 28:
		view._process(0.25)
	assert_true(view.rig.action().is_empty(), "it ends in its own time once the clock runs")
	_drop(f)


# --- observer-7 and 8: what is heard -------------------------------------------------------

func test_a_decoyed_missile_does_not_sound_like_a_kill() -> void:
	var main := _open("cold_war_01_convoy.json")
	var ship: Unit = main.simulation.unit_manager.get_faction_units(main.simulation.player_faction)[0]
	var threat := _round("cw90_harpoon", 40.0, 2.0)
	threat.position = ship.position + Vector2(2, 0)
	threat.aim_point = ship.position
	# Spec change (observed information): the sound came with the round's death. It now comes with
	# somebody seeing it, so the round has to be held.
	var tm := main.simulation.threat_manager
	threat.faction = "RED"
	threat.id = 990
	tm.mark_detected(ship.faction, threat, SimClock.sim_time, ship)
	var saved: Dictionary = SoundFx._last_played.duplicate()
	SoundFx._last_played.clear()
	tm.on_weapon_defeated(threat, "DECOYED", ship)
	assert_true(not SoundFx._last_played.has("intercept"), "nothing blew up")
	for launch: String in ["launch", "release", "gun", "torpedo_launch", "impact"]:
		assert_true(not SoundFx._last_played.has(launch), "and it is not taken for a %s" % launch)
	SoundFx._last_played.clear()
	tm.on_weapon_defeated(threat, "INTERCEPTED", ship)
	assert_true(not SoundFx._last_played.has("intercept"), "a round nobody holds is not heard to die")
	tm.mark_detected(ship.faction, threat, SimClock.sim_time, ship)
	tm.on_weapon_defeated(threat, "INTERCEPTED", ship)
	assert_true(SoundFx._last_played.has("intercept"), "a missile shot down is heard")
	SoundFx._last_played = saved
	for p: AudioStreamPlayer in SoundFx._players:
		p.stop()
	_close(main)


func _calls(main: Main) -> Array[String]:
	var heard: Array[String] = []
	main.voice.sink = func(line: Dictionary) -> void: heard.append(line.event)
	main.voice.busy = func() -> bool: return false
	main.voice.compression = func() -> float: return 1.0
	main.voice.muted = Callable()
	main.voice.enabled = true
	return heard


func test_a_hit_on_an_enemy_that_survives_is_called_once_a_salvo() -> void:
	var main := _open("cold_war_01_convoy.json")
	var sim := main.simulation
	var now := [100.0]
	var heard := _calls(main)
	main.voice.clock = func() -> float: return now[0]
	var foe: Unit = null
	for u: Unit in sim.unit_manager.units:
		if u.faction != sim.player_faction and not sim.track_manager.neutral_factions.has(u.faction) and u.spec.domain == "surface":
			foe = u
	var t := _track(sim, foe, foe.position, "surface")
	t.owner_faction = sim.player_faction
	sim.track_manager._tracks = {sim.player_faction: [t]}
	var spec := DataDB.weapon("cw90_harpoon")
	# Spec change (observed information): a held plot used to be enough for the crew to call a hit or a
	# kill. They call what a lookout reports, so one is put within sight.
	put_lookout_by(sim, foe)
	# Spec change (observed information): whose hit it was used to come from the weapon itself. It is ours
	# when the plot has a round of our own due.
	round_due(t, spec.id, SimClock.sim_time)
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	notice(sim)
	now[0] += 3.0
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	notice(sim)
	main.voice._process_frame(0.0)
	assert_eq(heard, ["target_hit"] as Array[String], "two hits of one salvo are one call")
	SimClock.sim_time += 60.0
	sim.track_manager.now_s = SimClock.sim_time
	now[0] += 60.0
	round_due(t, spec.id, SimClock.sim_time)
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	notice(sim)
	assert_eq(heard.size(), 2, "a later strike is called again")
	SimClock.sim_time += 60.0
	sim.track_manager.now_s = SimClock.sim_time
	now[0] += 60.0
	heard.clear()
	round_due(t, spec.id, SimClock.sim_time)
	t.identity = "NEUTRAL"
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	notice(sim)
	t.identity = "UNKNOWN"
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	notice(sim)
	t.identity = "HOSTILE"
	round_due(t, spec.id, -1000.0)
	sim.weapon_manager.weapon_impact.emit(foe.faction, spec, foe, true)
	notice(sim)
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, false)
	assert_true(heard.is_empty(), "no good word for a hit on a neutral or an unknown, another side's hit, or a miss")
	round_due(t, spec.id, SimClock.sim_time)
	Damage.apply(foe, 99999.0, "asm", sim.player_faction)
	sim.weapon_manager.weapon_impact.emit(sim.player_faction, spec, foe, true)
	sim.weapon_manager.unit_destroyed.emit(foe, sim.player_faction)
	notice(sim)
	assert_eq(heard, ["target_destroyed"] as Array[String], "a kill is called as a kill")
	_close(main)


## The chaff branch was once pasted over the sonar ping's own line, and decoyed missiles rang like a
## set going active. Each sound the builder names needs a branch of its own.
func test_every_transient_the_sound_builder_renders_has_its_own_branch() -> void:
	var source := FileAccess.get_file_as_string("res://tools/audio/build_audio.py")
	if source.is_empty():
		return
	var transient := source.get_slice("def transient(", 1).get_slice("\ndef ", 0)
	for kind in ["chaff", "ping"]:
		assert_eq(transient.count("elif kind == \"%s\"" % kind), 1, kind)
