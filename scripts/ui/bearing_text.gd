class_name BearingText
extends RefCounted
## How every readout words a contact held on a bearing alone: the bearing as it was taken, the unit
## that took it and how long ago. It is never worked out again from whichever ship is hooked.

const UNRESOLVED := "range unresolved"
## The longest name that leaves a contact list row room for the rest of the line.
const ROW_NAME_CHARS := 18
const ROW_UNRESOLVED := "no range"


## `short` is for a list row: no hull number, a very long name cut and fewer words for the missing
## range, so that all of it fits the narrowest list.
static func line(t: Track, now: float, short := false) -> String:
	var seen := t.bearing_observation()
	if not seen["valid"]:
		return "Bearing not recorded, " + UNRESOLVED
	var by: String = seen["by"] if seen["by"] != "" else "Reporting unit"
	if short:
		by = by.get_slice(" (", 0)
		if by.length() > ROW_NAME_CHARS:
			by = by.left(ROW_NAME_CHARS - 1).strip_edges() + "…"
	return "%s: BRG %s, %s ago, %s" % [by, Geo.format_bearing(seen["bearing_deg"]), Track._fmt_age(maxf(now - float(seen["time"]), 0.0)), ROW_UNRESOLVED if short else UNRESOLVED]
