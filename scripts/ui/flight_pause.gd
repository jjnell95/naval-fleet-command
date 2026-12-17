class_name FlightPause
extends RefCounted
## One watch on a particular airframe. Only the aviation manager's actual
## transition can stop time. The chart and F3 estimates are advisory.

signal changed(message: String)
signal triggered

const DEPARTURE := "launch"
const RETURNING := "return"
const EXIT := "exit"
const LANDING := "landing"
const READY := "ready"

var aircraft: Unit
var event := ""
var _reported_id := -1


static func action_for(a: Unit, side: String) -> String:
	if a == null or not a.alive or a.departed or a.faction != side or not a.is_aircraft():
		return ""
	match a.flight_state:
		Unit.FlightState.LAUNCHING:
			return DEPARTURE
		Unit.FlightState.AIRBORNE:
			if not a.returning:
				return RETURNING
			return EXIT if a.recovery_base == null else LANDING
		Unit.FlightState.RECOVERING:
			return LANDING
		Unit.FlightState.TURNAROUND, Unit.FlightState.RESERVE:
			return READY
	return ""


static func button_text(action: String) -> String:
	match action:
		READY: return "Pause when ready"
		RETURNING: return "Pause on RTB call"
		_: return "Pause at " + action


func armed() -> bool:
	return aircraft != null


func caption() -> String:
	return "%s · %s" % [aircraft.callsign, event] if armed() else ""


func reset() -> void:
	aircraft = null
	event = ""
	_reported_id = -1


## On reopening the schedule after a pause, show the flight that
## made the call. Looking at other flights must not move the watch.
func take_reported_id() -> int:
	var result := _reported_id
	_reported_id = -1
	return result


func cancel() -> void:
	if not armed():
		return
	var was := caption()
	reset()
	changed.emit("Flight pause cleared · " + was)


func arm(a: Unit, side: String) -> bool:
	var action := action_for(a, side)
	if action == "":
		return false
	aircraft = a
	event = action
	_reported_id = -1
	changed.emit("Flight pause set · " + caption())
	return true


func validate(side: String) -> void:
	if armed() and action_for(aircraft, side) != event:
		cancel()


func reported(a: Unit, action: String, side: String) -> void:
	if not armed() or aircraft != a or event != action or a.faction != side:
		return
	# A normal off-chart exit retires the aircraft before the report.
	if action == EXIT:
		if not a.departed:
			return
	elif not a.alive or a.departed:
		return
	var was := caption()
	reset()
	if action in [DEPARTURE, RETURNING, LANDING]:
		_reported_id = a.id
	SimClock.set_paused(true)
	triggered.emit()
	changed.emit("Flight pause · " + was)


func capture() -> Dictionary:
	return {"id": aircraft.id, "event": event} if armed() else {}


func restore(saved: Variant, units: Dictionary, side: String) -> void:
	reset()
	if not saved is Dictionary or not (saved.get("id") is int or saved.get("id") is float):
		return
	if not is_finite(saved.id) or int(saved.id) != saved.id:
		return
	var a: Unit = units.get(int(saved.id))
	var action := action_for(a, side)
	if action != "" and action == saved.get("event"):
		aircraft = a
		event = action
