class_name CoursePreview
extends RefCounted
## Eligibility at the cursor, before the more expensive sea-route check.
## Only the commander's own platforms and outbox are read. A submarine
## awaiting contact is counted separately from a crew ready to act now.

var total := 0
var accepted := 0
var waiting := 0
var ashore := 0
var returning := 0
var refuelling := 0
var queue_full := 0
var unavailable := 0
var candidates: Array[Unit] = []  # draw attempted legs, including the portion over land


func _init(selection: Array[Unit], side: String, target: Vector2, on_land: bool) -> void:
	var order := Order.move(target)
	for u: Unit in selection:
		if u.faction != side:
			continue
		total += 1
		if not UnitManager.can_accept_order(u, order):
			if u.airborne() and u.returning:
				returning += 1
			elif u.airborne() and u.tanking_on != null:
				refuelling += 1
			else:
				unavailable += 1
			continue
		if on_land and u.needs_sea_room():
			candidates.append(u)
			ashore += 1
			continue
		if SubmarineComms.should_queue(u, order):
			if u.comms_pending.size() >= SubmarineComms.MAX_PENDING:
				queue_full += 1
				continue
			waiting += 1
		candidates.append(u)
		accepted += 1


func title(append: bool) -> String:
	if accepted == 0:
		if ashore > 0:
			return "Choose open water"
		if returning == total and total > 0:
			return "Aircraft returning to base"
		if refuelling == total and total > 0:
			return "Aircraft refuelling"
		if queue_full == total and total > 0:
			return "Submarine order queue full"
		return "Platforms unavailable" if total > 1 else "Platform unavailable"
	var action := "Add waypoint" if append else "Set course"
	if total == 1:
		return action
	return "%s  ·  %d of %d eligible" % [action, accepted, total]


func notes() -> PackedStringArray:
	var out := PackedStringArray()
	if waiting > 0:
		if total == 1:
			out.append("Queued until the next check-in")
		else:
			out.append("%d now  ·  %d at check-in" % [accepted - waiting, waiting])
	if total < 2:
		return out
	var busy := PackedStringArray()
	if returning > 0:
		busy.append("%d returning" % returning)
	if refuelling > 0:
		busy.append("%d refuelling" % refuelling)
	if unavailable > 0:
		busy.append("%d unavailable" % unavailable)
	if not busy.is_empty():
		out.append("  ·  ".join(busy))
	if ashore > 0:
		out.append("%d need open water" % ashore if ashore > 1 else "1 needs open water")
	if queue_full > 0:
		out.append("%d full submarine order queues" % queue_full if queue_full > 1 else "1 full submarine order queue")
	return out
