class_name ThreatText
extends RefCounted
## The words for a reported incoming weapon, the same on the board, the banner, the chart, the 3D
## view, the menus and the radio. Reads the report and nothing behind it.

const SHORT := {"missile": "MSL", "air_missile": "AAM", "ballistic": "BM", "torpedo": "TORP", "shell": "GUN"}


## "MSL", or "MSL Kh-35?" once its seeker has given a probable type.
static func short_label(r: ThreatReport) -> String:
	var kind: String = SHORT.get(r.category, "WPN")
	return "%s %s?" % [kind, r.type_name] if r.type_name != "" else kind


static func status_word(r: ThreatReport) -> String:
	return ThreatReport.STATUS_WORDS[r.status]


## Who last saw it, with what, and how long ago when that is not now.
static func seen(r: ThreatReport, now: float) -> String:
	if r.active():
		return "Held by %s" % r.source_text()
	return "Not held for %s: %s. Last seen by %s" % [Track._fmt_age(r.age_s(now)), status_word(r), r.source_text()]


## "35 s", "30-50 s" when the error matters, "time not known" without a place and speed.
static func arrival(r: ThreatReport, target: Unit, now: float) -> String:
	var times := r.arrival_s(SubmarineComms.reported_position(target), now)
	if times.is_empty():
		return "time not known"
	if times[2] - times[0] > maxf(times[1] * 0.3, 6.0):
		return "%d-%d s" % [int(times[0]), int(times[2])]
	return "%d s" % int(times[1])


## The same for a crowded row or the chart: "35s", "30-50s", "--".
static func short_arrival(r: ThreatReport, target: Unit, now: float) -> String:
	var text := arrival(r, target, now)
	return "--" if text.begins_with("time") else text.replace(" s", "s")


## Where it is: a place with its error, or the bearing as it was taken and by whom.
static func place(r: ThreatReport, now: float) -> String:
	if r.has_place():
		return "Placed to +/-%.1f nm" % r.error_at(now)
	return "Bearing %s from %s, range not known" % [Geo.format_bearing(r.bearing_deg), r.bearing_by if r.bearing_by != "" else "the listener"]


static func motion(r: ThreatReport) -> String:
	if not r.has_place():
		return "Course and speed not known"
	return "Course %03d° · Speed %d kn, measured" % [int(roundf(r.course_deg)) % 360, int(roundf(r.speed_kn / 10.0) * 10.0)] if r.has_kinematics else "Course and speed not measured yet"


## Whom it seems to be for. A guess is marked as one, in words here and with "?" on a row.
static func target(entry: Dictionary) -> String:
	if entry.is_empty():
		return "Not seen to threaten anyone"
	var name := (entry["target"] as Unit).callsign
	return "Coming at %s" % name if entry["confidence"] == "probable" else "Possibly coming at %s" % name


## A line on the most urgent inbound round and what is being done about it, or "" with none.
static func most_urgent(unit_manager: UnitManager, threat_manager: ThreatManager, weapon_manager: WeaponManager, faction: String, now: float) -> String:
	var inbound := CommanderPicture.inbound(unit_manager, threat_manager, faction)
	if inbound.is_empty():
		return ""
	var entry: Dictionary = inbound[0]
	var r: ThreatReport = entry["report"]
	var answer := DefenceAnswer.force(unit_manager, threat_manager, weapon_manager, r, entry["target"], now)
	return "\nMost urgent: %s %s, %s, %s. %s" % [r.label(), r.tag(), target(entry).to_lower().left(1) + target(entry).substr(1), arrival(r, entry["target"], now), DefenceAnswer.line(answer)]


## The card for one report: chart hover and the 3D caption.
static func card(r: ThreatReport, entry: Dictionary, now: float, why := "") -> PackedStringArray:
	var lines := PackedStringArray(["DETECTED WEAPON %s — %s" % [r.tag(), r.label()], seen(r, now), place(r, now), motion(r)])
	if entry.is_empty():
		lines.append(target(entry))
	else:
		lines.append("%s · %s" % [target(entry), arrival(r, entry["target"], now)])
	if why != "":
		lines.append(why)
	return lines
