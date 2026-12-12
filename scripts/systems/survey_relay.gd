extends RefCounted
## Fictional research exercise. The first marked float holds the assignment and the submarine
## must visit it and return to a communication depth. All progress lives on saved objectives.

const SAMPLE_RADIUS_NM := 0.7
const SEARCH_S := 40.0
const UPDATED_SEARCH_S := 12.0
const WIND_CHANGE_S := 210.0


static func sites(sim: Simulation) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rules: Dictionary = sim.scenario.get("survey_relay", {})
	if rules.is_empty():
		return result
	var task := sim.mission_manager.objective("survey_mark")
	if task == null:
		return result
	var state := task.practice_state
	for site: Dictionary in rules.floats:
		if task.complete and site.id != state.get("chosen", ""):
			continue
		var center := Vector2(site.center_nm[0], site.center_nm[1])
		var label := str(site.name)
		if state.get("drifted", false):
			var drift := Vector2(site.drift_nm[0], site.drift_nm[1])
			var angle := deg_to_rad(float(posmod(_weather_seed(sim), 5) - 3) * 12.0)
			center += drift.rotated(angle)
			label += " · drift"
		if task.complete:
			label += " · assigned"
		result.append({"id": site.id, "center": center, "radius_nm": site.radius_nm, "text": label})
	return result


static func mark(sim: Simulation, source: Unit) -> bool:
	var rules: Dictionary = sim.scenario.get("survey_relay", {})
	if rules.is_empty() or sim.mission_manager.result != MissionManager.Result.RUNNING:
		return false
	if source == null or not source.alive or source.callsign != rules.aircraft or source.flight_state != Unit.FlightState.AIRBORNE:
		return false
	var task := sim.mission_manager.objective("survey_mark")
	var sample := sim.mission_manager.objective("survey_sample")
	if task == null or sample == null:
		return false
	var state := task.practice_state
	for site in sites(sim):
		if source.position.distance_to(site.center) > float(site.radius_nm):
			continue
		if not task.complete:
			state["chosen"] = site.id
			state["updated"] = bool(state.get("drifted", false))
			state["status"] = "%s marked" % site.text
			sample.practice_state["status"] = "Handoff queued. Plot Survey 1 to the center of the assigned ring."
			_announce(sim, ["survey_mark"], "%s marked. Sample request queued for Survey 1. Plot the boat to the ring center and dive to Patrol depth." % site.text)
			return true
		if sample.complete or state.get("collected", false):
			sim.operation_message.emit("Survey 1 already has the sample. Swift 1 is clear to return.")
		elif state.get("drifted", false) and not state.get("updated", false):
			state["updated"] = true
			_announce(sim, [], "Swift 1 has marked the new position. Survey 1 needs 12 seconds submerged at the float. Swift 1 is clear to return.")
		else:
			sim.operation_message.emit("This float already has a current mark.")
		return false
	if source.magazine_count("ex_signal_dart") > 0:
		sim.operation_message.emit("Signal landed outside the survey ring. Fly inside the ring before releasing the next dart.")
	elif task.complete:
		sim.operation_message.emit("Final signal missed. Survey 1 can finish from the first mark. Return Swift 1 to Kite Field.")
	else:
		sim.operation_message.emit("Both signals have missed. Restart the exercise from the Mission menu to fly again.")
	return false


static func receive_assignment(sim: Simulation, unit: Unit, order: Order) -> void:
	if unit.callsign != str(sim.scenario.survey_relay.boat) or order.origin != "player" or not order.execution_accepted:
		return
	var manager := sim.mission_manager
	var task := manager.objective("survey_mark")
	var sample := manager.objective("survey_sample")
	if manager.result != MissionManager.Result.RUNNING or task == null or sample == null or not task.complete or sample.complete:
		return
	var state := task.practice_state
	var site := sites(sim)[0]
	if not state.get("received", false) and order.target_pos.distance_to(site.center) <= float(site.radius_nm):
		state["received"] = true
		sample.practice_state["status"] = "Assignment received. Search the ring center at Patrol depth."
		_announce(sim, [], "Survey 1 received the %s float assignment. Allow %d seconds at the float at Patrol depth." % ["Outer" if state.chosen == "far" else "Inner", int(UPDATED_SEARCH_S if state.get("updated", false) else SEARCH_S)])


static func restore_weather(sim: Simulation) -> void:
	var task := sim.mission_manager.objective("survey_mark")
	if task != null and task.practice_state.get("drifted", false):
		var weather: Dictionary = sim.scenario.get("environment", {}).duplicate()
		weather.merge(sim.scenario.survey_relay.squall, true)
		var light := Detection.light
		Detection.set_environment(weather)
		Detection.light = light


static func tick(sim: Simulation, dt: float) -> void:
	var manager := sim.mission_manager
	if manager.result != MissionManager.Result.RUNNING:
		return
	var task := manager.objective("survey_mark")
	if task == null:
		return
	var state := task.practice_state
	if not state.get("drifted", false) and SimClock.sim_time >= WIND_CHANGE_S + posmod(_weather_seed(sim), 15):
		state["drifted"] = true
		restore_weather(sim)
		_announce(sim, [], "The wind has shifted. Float rings now show the drift. A second aircraft mark shortens a submerged search to 12 seconds.")
	var sample := manager.objective("survey_sample")
	if not task.complete or sample == null or sample.complete:
		return
	for boat: Unit in sim.unit_manager.units:
		if boat.callsign != str(sim.scenario.survey_relay.boat) or not boat.alive:
			continue
		if not state.get("collected", false):
			var site := sites(sim)[0]
			if boat.depth_m > SubmarineComms.DEPTH_M and boat.position.distance_to(site.center) <= SAMPLE_RADIUS_NM:
				state["search_s"] = float(state.get("search_s", 0.0)) + dt
				var required := UPDATED_SEARCH_S if state.get("updated", false) else SEARCH_S
				if state.search_s >= required:
					state["collected"] = true
					if not SubmarineComms.restricted(boat):
						sample.practice_state["status"] = "Sample collected. Return Survey 1 to Periscope depth."
						_announce(sim, [], "Survey 1 has the sample. Bring the boat to Periscope depth to transmit the record.")
		elif boat.depth_m <= SubmarineComms.DEPTH_M + 0.01 and SubmarineComms.connected(boat):
			var completed := ["survey_sample"]
			if state.chosen == "far":
				completed.append("far_bonus")
			sample.practice_state["status"] = "Sample confirmed at check-in"
			_announce(sim, completed, "Survey 1 checking in. Sample received from the %s float." % ("Outer" if state.chosen == "far" else "Inner"))
		return


static func _weather_seed(sim: Simulation) -> int:
	return sim.variation_seed if sim.variation_seed >= 0 else sim.base_seed


static func _announce(sim: Simulation, objectives: Array, message: String) -> void:
	sim.mission_manager.apply_update({"complete": objectives}, SimClock.sim_time, message)
	sim.operation_message.emit(message)
