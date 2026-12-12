class_name SubmarineComms
extends RefCounted
## Classic command abstraction: a receive-only summons can call a boat to a communication
## window, while detailed orders and reports wait for shallow water. 150 ft is the original
## game's threshold, not a claim about every real antenna. Crews keep their existing task.
const DEPTH_M := 45.72
const WINDOW_S := 60.0
const INTERVALS := [0.0, 3600.0, 7200.0, 14400.0]
const MAX_PENDING := 64
## A boat's own defensive acts are never held for a check-in: the crew carries them out as soon
## as it is told, or before.
const NEVER_QUEUED := [Order.Type.WITHDRAW_SUB_ORDER, Order.Type.REQUEST_SUB_CHECKIN, Order.Type.EVADE, Order.Type.DEPLOY_COUNTERMEASURES, Order.Type.DESIGNATE]

## Reports a boat has made at a check-in since the simulation last asked: {unit, event} with event
## `initiative_report`; the words are the unit's comms_initiative_report.
static var events: Array = []


static func restricted(u: Unit) -> bool:
	return u != null and u.spec != null and u.is_submarine() and u.comms_enabled


static func connected(u: Unit) -> bool:
	return not restricted(u) or (u.alive and u.depth_m <= DEPTH_M + 0.01)


static func should_queue(u: Unit, o: Order) -> bool:
	return restricted(u) and not connected(u) and o.origin == "player" and o.type not in NEVER_QUEUED


static func initialize(u: Unit, now: float) -> void:
	if u.comms_report.is_empty():
		_report(u, now)  # starting deployment is the commander's last known report
	if u.comms_next_check_s < 0.0 and u.comms_interval_s > 0.0:
		u.comms_next_check_s = now + u.comms_interval_s


static func queue_order(u: Unit, o: Order, now := -1.0) -> bool:
	if u.comms_pending.size() >= MAX_PENDING:
		o.receipt = "Submarine order queue full; wait for a check-in."
		o.execution_accepted = false
		return false
	var data := {}
	# Plain dictionaries preserve references through SimSnapshot's existing Unit/Track codec;
	# never store an Order object in a saved engagement. Copy arrays so caller edits cannot
	# silently change an already transmitted instruction.
	for property: Dictionary in o.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = o.get(property["name"])
			data[property["name"]] = value.duplicate(true) if value is Array or value is Dictionary else value
	pending(u)  # assign tickets to any legacy entries first
	data["comms_ticket"] = _new_ticket(u)
	data["queued_s"] = now
	data["label"] = o.describe()
	u.comms_pending.append(data)
	_receipt(u, data.label, "Queued", "Desk", now, data.comms_ticket)
	o.receipt = "Queued for submarine check-in · %d pending" % u.comms_pending.size()
	o.execution_accepted = true
	return true


static func take_pending(u: Unit) -> Array[Order]:
	var out: Array[Order] = []
	for data: Dictionary in pending(u):
		var o := _decode(data)
		o.comms_label = data.label
		o.receipt = ""
		out.append(o)
	u.comms_pending.clear()
	return out


static func _decode(data: Dictionary) -> Order:
	var o := Order.new()
	for property: Dictionary in o.get_property_list():
		var key: String = property["name"]
		if not int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE or not data.has(key):
			continue
		var current: Variant = o.get(key)
		if current is Array and data[key] is Array:
			current.assign(data[key])
		else:
			o.set(key, data[key])
	# Repair-preview saves used ID 43 for repair priority. Main's order of that ID
	# includes the designation field, which the preview did not serialize.
	if o.type == Order.Type.SNORKEL and data.has("repair_priority") and not data.has("designation"):
		o.type = Order.Type.SET_REPAIR_PRIORITY
	return o


static func _new_ticket(u: Unit) -> int:
	var ticket := u.comms_next_ticket
	u.comms_next_ticket += 1
	return ticket


## Older engagements lack timestamps and IDs. Give their entries stable IDs before
## the desk offers withdrawal, leaving their original submission time unknown.
static func pending(u: Unit) -> Array[Dictionary]:
	for entry in u.comms_pending:
		if int(entry.get("comms_ticket", 0)) <= 0:
			entry["comms_ticket"] = _new_ticket(u)
			entry["queued_s"] = -1.0
			entry["label"] = _decode(entry).describe()
	return u.comms_pending


static func withdraw(u: Unit, order: Order, now: float) -> bool:
	for entry in pending(u):
		if entry.comms_ticket != order.comms_ticket:
			continue
		u.comms_pending.erase(entry)
		_receipt(u, entry.label, "Withdrawn", "Desk", now, entry.comms_ticket)
		order.receipt = "Withdrawn at desk · " + str(entry.label)
		return true
	order.receipt = "This request is no longer pending."
	return false


static func _receipt(u: Unit, label: String, state: String, source: String, now: float, ticket: int, completed := -1.0) -> Dictionary:
	var entry := {"label": label, "state": state, "source": source, "time": now, "ticket": ticket, "completed": completed}
	u.comms_receipts.append(entry)
	if u.comms_receipts.size() > MAX_PENDING:
		u.comms_receipts.pop_front()
	return entry


static func delivered(u: Unit, order: Order, accepted: bool, now: float) -> void:
	var label := order.describe() if order.comms_label.is_empty() else order.comms_label
	var entry := _receipt(u, label, "Received" if accepted else "Declined", "Crew", now, order.comms_ticket)
	if not accepted:
		return
	u.comms_confirmed = entry
	_report(u, now)
	if not restricted(u):
		return
	# Keep a completion separate from acceptance for orders with an observable end.
	# An assignment such as a repeating patrol has no single completion time.
	var goal: Variant
	var axis := ""
	match order.type:
		Order.Type.MOVE:
			axis = "route"
			goal = order.target_pos
		Order.Type.SET_COURSE:
			axis = "course"
			goal = u.ordered_heading_deg
		Order.Type.SET_DEPTH:
			axis = "depth"
			goal = u.comms_return_depth_m if u.comms_phase in ["ascending", "reporting"] else u.ordered_depth_m
		Order.Type.SET_SPEED, Order.Type.STOP:
			axis = "speed"
			goal = u.ordered_speed_kn
	if order.type in Unit.NAVIGATION_ORDERS:
		u.comms_navigation.erase("route")
		u.comms_navigation.erase("course")
	if axis != "":
		u.comms_navigation[axis] = {"label": label, "ticket": order.comms_ticket, "goal": goal, "generation": u.order_generation, "reached": -1.0}


static func observe_navigation(u: Unit, now: float) -> void:
	for axis: String in u.comms_navigation.keys():
		var watch: Dictionary = u.comms_navigation[axis]
		if float(watch.reached) < 0.0:
			if axis in ["route", "course"] and (watch.generation != u.order_generation or u.coast_blocked):
				u.comms_navigation.erase(axis)
				continue
			var reached := false
			match axis:
				"course":
					reached = is_zero_approx(angle_difference(deg_to_rad(u.heading_deg), deg_to_rad(watch.goal)))
				"route":
					reached = u.waypoints.is_empty() and u.position.distance_to(watch.goal) <= Movement.ARRIVAL_MIN_NM
				"speed":
					reached = is_equal_approx(u.speed_kn, watch.goal) and is_equal_approx(u.ordered_speed_kn, watch.goal)
				"depth":
					reached = is_equal_approx(u.depth_m, watch.goal) and is_equal_approx(u.ordered_depth_m, watch.goal)
			if reached:
				watch.reached = now
		if float(watch.reached) >= 0.0 and connected(u):
			_receipt(u, watch.label, "Completed", "Crew", now, watch.ticket, watch.reached)
			u.comms_navigation.erase(axis)


static func on_order(u: Unit, o: Order, now: float) -> bool:
	match o.type:
		Order.Type.REQUEST_SUB_CHECKIN:
			initialize(u, now)
			if connected(u):
				_report(u, now)
				o.receipt = "Submarine already at communication depth."
			else:
				_begin(u)
				o.receipt = "Check-in requested; full orders wait for communication depth."
			return true
		Order.Type.SET_SUB_COMMS_INTERVAL:
			u.comms_interval_s = o.comms_interval_s
			u.comms_next_check_s = now + o.comms_interval_s if o.comms_interval_s > 0.0 else -1.0
			o.receipt = "Check-in on demand" if o.comms_interval_s <= 0.0 else "Check-in every %d hours" % int(o.comms_interval_s / 3600.0)
			return true
		Order.Type.SET_DEPTH:
			# A newly received depth instruction wins over the pre-check-in depth.
			if u.comms_phase in ["ascending", "reporting"]:
				u.comms_return_depth_m = clampf(o.depth_m, 0.0, u.spec.max_depth_m)
				o.receipt = "Depth order received; execute after communication window."
				return true
	return false


## Returns orders ready for delivery. UnitManager rechecks current capability and emits the
## normal order signals only when each command is actually delivered to its crew.
static func step(u: Unit, now: float) -> Array[Order]:
	var ready: Array[Order] = []
	if not restricted(u) or not u.alive:
		return ready
	initialize(u, now)
	if connected(u):
		observe_navigation(u, now)  # release earlier completions before receiving new orders
		if u.comms_phase == "ascending":
			u.comms_phase = "reporting"
			u.comms_window_until_s = now + WINDOW_S
			u.comms_next_check_s = now + u.comms_interval_s if u.comms_interval_s > 0.0 else -1.0
		_report(u, now)
		u.comms_next_check_s = now + u.comms_interval_s if u.comms_interval_s > 0.0 else -1.0
		if not u.comms_initiative.is_empty():
			u.comms_initiative_report = "While out of touch: " + "; ".join(u.comms_initiative)
			u.comms_initiative.clear()
			if events.size() < 256:
				events.append({"unit": u, "event": "initiative_report"})
		ready = take_pending(u)
		if u.comms_phase == "reporting":
			if now >= u.comms_window_until_s:
				if u.snorkel_on:
					# Told in the window to snorkel: she stays up to charge, and the depth she came
					# up from is the one she goes back to once the charge is done.
					u.snorkel_return_depth_m = u.comms_return_depth_m if u.comms_return_depth_m > Unit.PERISCOPE_DEPTH_M else -1.0
				else:
					u.ordered_depth_m = maxf(u.comms_return_depth_m, 0.0)
				u.comms_return_depth_m = -1.0
				u.comms_phase = "submerged"
			else:
				u.ordered_depth_m = minf(u.ordered_depth_m, DEPTH_M)
		return ready
	if u.comms_phase == "ascending":
		# Emergency evasion may defer a check-in; resume ascent once its maneuver ends.
		if u.evasion_remaining_s <= 0.0:
			u.ordered_depth_m = minf(u.ordered_depth_m, DEPTH_M)
	elif u.comms_next_check_s >= 0.0 and now >= u.comms_next_check_s and u.evasion_remaining_s <= 0.0:
		_begin(u)
	return ready


static func configure(u: Unit, enabled: bool, now: float) -> Array[Order]:
	var pending: Array[Order] = []
	if not u.is_submarine():
		return pending
	var was_enabled := u.comms_enabled
	u.comms_enabled = enabled
	if enabled:
		if not was_enabled:
			# Immediate control has kept the commander's picture current. Starting windows
			# takes that known deployment as the new report; reapplying an already active
			# option must never reset a saved check-in timer or an ascent in progress.
			_report(u, now)
			u.comms_next_check_s = now + u.comms_interval_s if u.comms_interval_s > 0.0 else -1.0
		initialize(u, now)
	else:
		if u.comms_return_depth_m >= 0.0:
			u.ordered_depth_m = u.comms_return_depth_m
		u.comms_return_depth_m = -1.0
		u.comms_window_until_s = -1.0
		u.comms_phase = "submerged"
		observe_navigation(u, now)
		u.comms_navigation.clear()
		pending = take_pending(u)
	return pending


static func _begin(u: Unit) -> void:
	if u.comms_phase in ["ascending", "reporting"]:
		return
	u.comms_return_depth_m = u.ordered_depth_m
	u.comms_phase = "ascending"
	u.ordered_depth_m = minf(u.ordered_depth_m, DEPTH_M)


static func take_events() -> Array:
	var out := events
	events = []
	return out


static func _report(u: Unit, now: float) -> void:
	u.comms_last_report_s = now
	var task := "Holding course" if u.ordered_speed_kn > 0.0 else "Holding position"
	if u.has_station():
		task = u.station_label if u.station_label != "" else u.station_kind.capitalize() + " station"
	elif not u.waypoints.is_empty():
		task = "Transit · %d legs remaining" % u.waypoints.size()
	u.comms_report = {"assignment": task, "position": u.position, "heading_deg": u.heading_deg, "speed_kn": u.speed_kn, "depth_m": u.depth_m, "health": u.health}


static func reported_position(u: Unit) -> Vector2:
	return u.comms_report.get("position", u.position) if not connected(u) else u.position


static func reported_heading(u: Unit) -> float:
	return float(u.comms_report.get("heading_deg", u.heading_deg)) if not connected(u) else u.heading_deg


static func reported_speed(u: Unit) -> float:
	return float(u.comms_report.get("speed_kn", u.speed_kn)) if not connected(u) else u.speed_kn


static func reported_depth(u: Unit) -> float:
	return float(u.comms_report.get("depth_m", u.depth_m)) if not connected(u) else u.depth_m


static func status(u: Unit, now: float) -> String:
	if not restricted(u): return "Communications: immediate"
	var state := "connected" if connected(u) else ("ascending to check in" if u.comms_phase == "ascending" else "submerged · last report %s ago" % _duration(now - u.comms_last_report_s))
	return "%s · %d queued for next check-in" % [state, u.comms_pending.size()]


static func stamp(time: float) -> String:
	return Geo.format_duration(time) if time >= 0.0 else "Time unavailable"


static func receipt_text(entry: Dictionary) -> String:
	var line := "%s · %s %s · %s" % [stamp(entry.time), entry.source, entry.state.to_lower(), entry.label]
	if entry.completed >= 0.0 and int(entry.completed) < int(entry.time):
		line += " (completed aboard %s)" % stamp(entry.completed)
	return line


static func detail(u: Unit, now: float) -> String:
	var lines := PackedStringArray()
	var next := "on demand" if u.comms_interval_s <= 0.0 else "in " + _duration(maxf(u.comms_next_check_s - now, 0.0))
	lines.append("Check-in %s" % next)
	if not connected(u):
		lines.append("Crew updates unavailable since %s" % stamp(u.comms_last_report_s))
	var waiting := {}
	for request in pending(u):
		waiting[request.comms_ticket] = true
		lines.append("Desk pending #%d · %s · %s" % [request.comms_ticket, stamp(request.queued_s), request.label])
	var history := PackedStringArray()
	for i in range(u.comms_receipts.size() - 1, -1, -1):
		var entry := u.comms_receipts[i]
		if entry.state != "Queued" or not waiting.has(entry.ticket):
			history.append(receipt_text(entry))
	if not history.is_empty():
		lines.append("Command record · latest first")
		lines.append_array(history)
	if not u.comms_note.is_empty():
		lines.append(u.comms_note)
	if not u.comms_initiative_report.is_empty():
		lines.append(u.comms_initiative_report)
	return "\n".join(lines)


static func _duration(seconds: float) -> String:
	var s := maxi(ceili(seconds), 0)
	if s >= 3600: return "%dh %dm" % [s / 3600, (s % 3600) / 60]
	if s >= 60: return "%dm %ds" % [s / 60, s % 60]
	return "%ds" % s
