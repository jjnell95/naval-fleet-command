extends RefCounted
## A sampled history of the player's own chart, retained across saves. The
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

	## Add each displayed mark once, with a packed copy for saves. Packing as
	## we sample avoids revisiting the entire watch when an autosave is due.
	var _points := PackedVector2Array()
	var _ink := PackedColorArray()
	var _symbols := PackedByteArray()
	var _text := PackedStringArray()

	func add(key: String, mark: Mark) -> void:
		plots[key] = mark
		_points.append(mark.position)
		_ink.append(mark.color)
		_symbols.append(mark.frame)
		_symbols.append(int(mark.rotary))
		_text.append(key)
		_text.append(mark.number)
		_text.append(mark.description)
		_text.append(mark.domain)

	func snapshot() -> Dictionary:
		return {"time": time_s, "message": message, "bearings": bearings,
			"points": _points.duplicate(), "ink": _ink.duplicate(),
			"symbols": _symbols.duplicate(), "text": _text.duplicate()}

	func read(d: Dictionary, remaining: int) -> bool:
		if not d.get("time") is float or not is_finite(d.time) or not d.get("message") is String:
			return false
		if not d.get("bearings") is int or d.bearings < 0:
			return false
		if not d.get("points") is PackedVector2Array or not d.get("ink") is PackedColorArray:
			return false
		if not d.get("symbols") is PackedByteArray or not d.get("text") is PackedStringArray:
			return false
		var points: PackedVector2Array = d.points
		var ink: PackedColorArray = d.ink
		var symbols: PackedByteArray = d.symbols
		var text: PackedStringArray = d.text
		var n := points.size()
		if n > remaining or ink.size() != n or symbols.size() != 2 * n or text.size() != 4 * n:
			return false
		time_s = d.time
		message = d.message
		bearings = d.bearings
		_points = points.duplicate()
		_ink = ink.duplicate()
		_symbols = symbols.duplicate()
		_text = text.duplicate()
		var frame_count := MapSymbols.Frame.size()
		for i in n:
			var key := text[i * 4]
			var frame := symbols[i * 2]
			var color := ink[i]
			if plots.has(key) or not points[i].is_finite() or not Vector4(color.r, color.g, color.b, color.a).is_finite():
				return false
			if frame >= frame_count or symbols[i * 2 + 1] > 1:
				return false
			if key.begins_with("u:"):
				own += 1
			elif not key.begins_with("t:"):
				return false
			var mark := Mark.new()
			mark.position = points[i]
			mark.color = color
			mark.frame = frame as MapSymbols.Frame
			mark.rotary = symbols[i * 2 + 1] == 1
			mark.number = text[i * 4 + 1]
			mark.description = text[i * 4 + 2]
			mark.domain = text[i * 4 + 3]
			plots[key] = mark
		return true

var frames: Array[Sample] = []
var events: Array[Dictionary] = []
var interval_s := INITIAL_INTERVAL_S
var _mark_count := 0


## The same recording follows a saved engagement. A missing or malformed
## optional recording must never prevent a player loading the mission.
func snapshot() -> Dictionary:
	var samples: Array[Dictionary] = []
	for sample in frames:
		samples.append(sample.snapshot())
	return {"interval": interval_s, "frames": samples, "events": events.duplicate(true)}


func restore(data: Variant, now: float) -> bool:
	if not data is Dictionary or not data.get("frames") is Array or not data.get("events") is Array:
		return false
	if not data.get("interval") is float or not is_finite(data.interval) or data.interval < INITIAL_INTERVAL_S:
		return false
	var samples: Array = data.frames
	if samples.is_empty() or samples.size() > MAX_FRAMES:
		return false
	var restored: Array[Sample] = []
	var count := 0
	for row: Variant in samples:
		var sample := Sample.new()
		if not row is Dictionary or not sample.read(row, MAX_MARKS - count):
			return false
		if sample.time_s < 0 or sample.time_s > now or (not restored.is_empty() and sample.time_s <= restored.back().time_s):
			return false
		restored.append(sample)
		count += sample.plots.size()
	var reports: Array[Dictionary] = []
	for event: Variant in data.events:
		if not event is Dictionary or not event.get("time_s") is float or not is_finite(event.time_s):
			return false
		if event.time_s < restored.front().time_s or event.time_s > now or not event.get("label") is String:
			return false
		var point: Variant = event.get("position")
		if not event.get("flight") is bool or not point is Vector2 or (point != Vector2.INF and not point.is_finite()):
			return false
		reports.append({"time_s": event.time_s, "label": event.label, "position": point, "flight": event.flight})
	frames = restored
	events = reports
	interval_s = data.interval
	_mark_count = count
	return true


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
		sample.add("u:%d" % u.id, mark)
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
		sample.add("t:" + t.id, mark)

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


## Events retain what the player knew at the time. Objectives stay in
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
