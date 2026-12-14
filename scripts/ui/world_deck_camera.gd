extends RefCounted
## Fixed posts and the active flight line. This camera lives inside
## Tether. Leaving it restores the same orbit and the same chart selection.

const Art := preload("res://scripts/ui/world_light_points.gd")
const Field := preload("res://scripts/ui/world_airfield.gd")
const Flight := preload("res://scripts/ui/world_flight_camera.gd")
const NAMES := ["Bridge", "Deck", "Astern"]
const AIRCRAFT := 3
const SHIP_POSTS := NAMES + ["Aircraft"]
const BASE_POSTS := Field.POSTS + ["Aircraft"]
const COMPASS := ["N", "E", "S", "W"]
const MAX_PAN := 76.0
const MAX_TILT := 38.0
const FOV := 72.0

var ship: Unit
var post := 0
var pan := Vector2.ZERO
var lens := 1.0
var bearing := 0.0


static func available(record: Dictionary, focus: Dictionary) -> Unit:
	var id := str(record.get("model_id", ""))
	if not (Art.POSTS.has(id) or Field.supports(id)) or record.get("root") == null:
		return null
	var entry: Dictionary = record.get("entry", {})
	if entry.get("kind") != "own" or entry.get("unit") != focus.get("unit"):
		return null
	var u: Unit = entry.get("unit")
	if u == null or u.spec == null or u.spec.id != record.model_id:
		return null
	if not u.alive or u.departed or record.get("dying_since", -1.0) >= 0.0:
		return null
	return u


func choose(u: Unit, index := 0) -> void:
	ship = u
	post = clampi(index, 0, names().size() - 1)
	pan = Vector2.ZERO
	lens = 1.0


func drag(dx: float, dy: float) -> void:
	pan.x = clampf(pan.x + dx * 0.23 * lens, -MAX_PAN, MAX_PAN)
	pan.y = clampf(pan.y - dy * 0.23 * lens, -MAX_TILT, MAX_TILT)


func zoom_by(factor: float) -> void:
	lens = clampf(lens * factor, 0.25, 1.25)


func save() -> Dictionary:
	return {"id": ship.id, "post": post, "x": pan.x, "y": pan.y, "lens": lens}


func restore(u: Unit, data: Variant) -> void:
	choose(null)
	if u == null or u.spec == null or not u.alive or u.departed or not (Art.POSTS.has(u.spec.id) or Field.supports(u.spec.id)):
		return
	if not data is Dictionary or not data.get("id") is int or data.id != u.id:
		return
	if not data.get("post") is int or data.post < 0 or data.post >= _posts_for(u).size():
		return
	for key: String in ["x", "y", "lens"]:
		if not data.get(key) is float or not is_finite(data[key]):
			return
	choose(u, data.post)
	pan = Vector2(clampf(data.x, -MAX_PAN, MAX_PAN), clampf(data.y, -MAX_TILT, MAX_TILT))
	zoom_by(data.lens)


static func _posts_for(u: Unit) -> Array:
	if u == null or u.spec == null:
		return NAMES
	if Field.supports(u.spec.id):
		return BASE_POSTS
	return SHIP_POSTS if Flight.available(u.spec.id) else NAMES


func names() -> Array:
	return _posts_for(ship)


func place(shot: Dictionary, hull: Node3D, bounds := AABB()) -> void:
	var id := ship.spec.id
	var anchor: Array = Field.anchor(id, post, bounds) if Field.supports(id) else Art.POSTS[id][post]
	var yaw := deg_to_rad(anchor[1] + pan.x)
	var elevation := deg_to_rad(anchor[2] + pan.y)
	# The eye moves with the hull. Keep the horizon upright in a swell.
	var eye: Vector3 = hull.transform * (anchor[0] as Vector3)
	var local := Vector3(cos(yaw) * cos(elevation), sin(elevation), sin(yaw) * cos(elevation))
	var facing := hull.basis.orthonormalized() * local
	bearing = wrapf(rad_to_deg(atan2(facing.x, -facing.z)), 0.0, 360.0)
	shot["eye"] = eye
	shot["look"] = eye + facing * 120.0
	shot["fov"] = FOV * lens


## A short compass strip on the large view. The amber index is the centre
## of the view. The ship can turn independently of a drag or a zoom.
func draw_compass(hud: Control, font: Font) -> void:
	if hud.size.x < 940.0:
		return
	var mid := floorf(hud.size.x * 0.5)
	var half := minf(218.0, mid - 308.0)
	var ink := Color("c9e2e8")
	var gold := Color("ffd76a")
	hud.draw_rect(Rect2(mid - half, 5.0, half * 2.0, 32.0), Color("071b28d9"))
	var look := roundi(bearing)
	for i in range(look - 40, look + 41):
		if i % 5 != 0:
			continue
		var x := roundf(mid + (i - bearing) * 5.7)
		if absf(x - mid) >= half - 13.0:
			continue
		var degrees := wrapi(i, 0, 360)
		var major := degrees % 10 == 0
		hud.draw_line(Vector2(x, 35), Vector2(x, 25 if major else 30), ink)
		if major:
			var text := "%03d" % degrees
			var cardinal := degrees % 90 == 0
			if cardinal:
				text = COMPASS[degrees / 90]
			hud.draw_string(font, Vector2(x - 15, 20), text, HORIZONTAL_ALIGNMENT_CENTER, 30, 12, gold if cardinal else ink)
	hud.draw_colored_polygon(PackedVector2Array([Vector2(mid, 27), Vector2(mid + 5, 36), Vector2(mid - 5, 36)]), gold)
