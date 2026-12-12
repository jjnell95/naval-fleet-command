extends RefCounted
## A sampled history of the player's own chart since scenario start or load. The
## recording owns values only. Never retain a Unit or Track that might later move,
## change allegiance or give a previously unknown contact a name.

const INITIAL_INTERVAL_S := 5.0
const MAX_FRAMES := 720
## A large custom fleet can cost much more per frame than a small scenario.
## Reduce sampling frequency before dropping any plotted unit from a frame.
const MAX_MARKS := 32768

class Mark:
	var position: Vector2
	var number: String
	var description: String
	var color: Color
	var frame: MapSymbols.Frame
	var domain: String
	var rotary: bool

class Sample:
	var time_s: float
	var plots: Dictionary[String, Mark] = {}
	var own := 0
	var bearings := 0
	var message := ""

var frames: Array[Sample] = []
var events: Array[Dictionary] = []
var interval_s := INITIAL_INTERVAL_S
var _mark_count := 0


func capture(chart: TacticalMap, time_s: float, radio: RadioNet = null, final := false) -> void:
	if not frames.is_empty():
		if not final and time_s < frames.back().time_s + interval_s:
			return
		if time_s == frames.back().time_s:
			_mark_count -= frames.back().plots.size()
			frames.pop_back()
	var sample := Sample.new()
	sample.time_s = time_s
	if radio != null and not radio.journal.is_empty():
		sample.message = radio.journal.back()
	for u: Unit in chart._own_units():
		var mark := Mark.new()
		mark.position = SubmarineComms.reported_position(u)
		mark.frame = MapSymbols.Frame.FRIENDLY
		mark.color = TacticalMap.COL_FRIENDLY
		mark.domain = TacticalMap._unit_domain(u)
		mark.rotary = u.spec.can_hover
		mark.number = chart.track_number_text(u)
		mark.description = u.callsign
		if not SubmarineComms.connected(u):
			mark.description += " · LAST REPORT"
			mark.color.a = TacticalMap.STALE_ALPHA
		sample.plots["u:%d" % u.id] = mark
	sample.own = sample.plots.size()
	for t: Track in chart._plotted_tracks():
		if t.status == Track.Status.LOST:
			continue
		if t.is_bearing_only():
			# A direction has no position to replay.
			sample.bearings += 1
			continue
		var mark := Mark.new()
		mark.position = t.position
		mark.frame = MapSymbols.frame_for_identity(t.identity)
		mark.color = chart.track_color(t)
		mark.domain = t.domain
		mark.rotary = t.classification >= Track.Classification.CLASS_KNOWN and MapSymbols.is_rotary(t.known_category)
		mark.number = chart.track_number_text(t)
		mark.description = "%s · %s" % [t.identity, t.description()]
		if t.status == Track.Status.STALE:
			mark.description += " · STALE"
			mark.color.a = TacticalMap.stale_alpha(t, time_s)
		sample.plots["t:" + t.id] = mark

	# Keep the opening and every second sample of a long or very busy watch.
	# An odd-length history keeps its last frame, so the next sample may
	# need to wait one more interval. Always include the exact final plot.
	while frames.size() > 1 and (frames.size() >= MAX_FRAMES or _mark_count + sample.plots.size() > MAX_MARKS):
		frames = frames.slice(0, frames.size(), 2)
		interval_s *= 2.0
		_mark_count = 0
		for kept in frames:
			_mark_count += kept.plots.size()
		if not final and time_s < frames.back().time_s + interval_s:
			return
	frames.append(sample)
	_mark_count += sample.plots.size()


## Events retain what the player knew at the time. Objectives and handoffs stay in
## the watch; flight reports share the same bounded history as the air board.
func add_event(at_s: float, label: String, position: Vector2, flight: bool) -> void:
	events.append({"time_s": at_s, "label": label, "position": position, "flight": flight})
	if flight:
		var flights := 0
		for i in range(events.size() - 1, -1, -1):
			if events[i].flight:
				flights += 1
				if flights > AirOperations.MAX_FLIGHT_HISTORY:
					events.remove_at(i)
					break


## A long replay may have thinned older frames. Use its first retained plot at
## or after the report; the event's timestamp and fix remain exact.
func frame_for_event(at_s: float) -> int:
	for i in frames.size():
		if frames[i].time_s >= at_s:
			return i
	return frames.size() - 1


## Use one frame of reference for the whole replay, even when a track drops out.
func bounds() -> Rect2:
	var box := Rect2()
	var first := true
	for sample in frames:
		for mark: Mark in sample.plots.values():
			box = Rect2(mark.position, Vector2.ZERO) if first else box.expand(mark.position)
			first = false
	return box.grow(1.0)
