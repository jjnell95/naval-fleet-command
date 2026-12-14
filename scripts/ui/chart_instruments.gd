class_name ChartInstruments
extends RefCounted
## The chart stays north-up. The tick rails are a distance ruler, tied to
## the same flat nautical-mile chart as the routes, not degrees of latitude.
## Draw these before the plot, so symbols and route handles stay on top.

const DIVISIONS := 5
const EDGE := Color(0.67, 0.85, 0.94, 0.48)
const INK := Color(0.86, 0.94, 0.97, 0.96)
const PLATE := Color(0.018, 0.065, 0.107, 0.79)
const SHADE := Color(0.01, 0.04, 0.09, 0.81)
const STAMP := Rect2(14, 14, 286, 52)
const AMBER := Color(1.0, 0.82, 0.50)
const STEP_INK := Color(0.78, 0.93, 0.99, 0.88)


static func has_room(extent: Vector2) -> bool:
	return extent.x >= 760.0 and extent.y >= 312.0


## First major tick on the rail, including the interval just off screen.
static func first_tick(origin: float, step: float) -> float:
	return fposmod(origin, step) - step


static func rails(ci: CanvasItem, extent: Vector2, origin: Vector2, step: float) -> void:
	if step < 10.0:
		return
	var majors := PackedVector2Array()
	var minors := PackedVector2Array()
	for horizontal: bool in [true, false]:
		var span := extent.x if horizontal else extent.y
		var other := extent.y if horizontal else extent.x
		var start := first_tick(origin.x if horizontal else origin.y, step)
		var count := ceili((span - start) * DIVISIONS / step)
		for i in count:
			var p := floorf(start + i * step / DIVISIONS) + 0.5
			if p < 1.0 or p >= span - 1.0:
				continue
			var big := i % DIVISIONS == 0
			var dst := majors if big else minors
			var length := 8.0 if big else 3.0
			if horizontal:
				dst.append(Vector2(p, 0))
				dst.append(Vector2(p, length))
				dst.append(Vector2(p, other))
				dst.append(Vector2(p, other - length))
			else:
				dst.append(Vector2(0, p))
				dst.append(Vector2(length, p))
				dst.append(Vector2(other, p))
				dst.append(Vector2(other - length, p))
	if not minors.is_empty():
		ci.draw_multiline(minors, EDGE, 1.0)
	if not majors.is_empty():
		ci.draw_multiline(majors, STEP_INK, 1.0)


static func plate(ci: CanvasItem, rect: Rect2) -> void:
	ci.draw_rect(Rect2(rect.position + Vector2(1, 2), rect.size), Color(SHADE, 0.45))
	ci.draw_rect(rect, PLATE)
	ci.draw_rect(rect, Color(EDGE, 0.36), false, 1.0)
	ci.draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), EDGE, 1.0)
	ci.draw_rect(Rect2(rect.position, Vector2(2, rect.size.y)), EDGE)


static func area_name(scenario: Dictionary) -> String:
	var name := str(scenario.get("theatre", "")).strip_edges().replace("\n", " ").to_upper()
	return name if not name.is_empty() else "LOCAL CHART"


static func conditions(env: Dictionary) -> String:
	var state := clampi(int(env.get("sea_state", 2)), 0, 6)
	var s := "SEA %d" % state if env.has("sea_state") else ""
	if env.has("wind_kn"):
		s += "    WIND %d KT" % roundi(float(env.wind_kn))
	if env.has("visibility_nm"):
		s += "    VIS %s NM" % String.num(float(env.visibility_nm), 1)
	return s.strip_edges()


static func stamp(ci: CanvasItem, font: Font, scenario: Dictionary) -> void:
	var r := STAMP
	plate(ci, r)
	var c := r.position + Vector2(28, 26)
	var weather := conditions(scenario.get("environment", {}))
	var p := r.position + Vector2(62, 30 if weather.is_empty() else 20)
	var span := r.size.x - 69.0
	var name := area_name(scenario)
	# Custom theatres can have arbitrarily long names.
	if font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > span:
		name = name.left(24)
		while name.length() > 0 and font.get_string_size(name + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > span:
			name = name.left(-1)
		name += "…"
	ci.draw_string(font, p, name, HORIZONTAL_ALIGNMENT_LEFT, span, 14, INK)
	ci.draw_string(font, p + Vector2(0, 19), weather, HORIZONTAL_ALIGNMENT_LEFT, span, 11, STEP_INK)
	ci.draw_line(c + Vector2(25.5, -17), c + Vector2(25.5, 17), EDGE, 1.0)
	ci.draw_arc(c, 18.0, -1.11, TAU - 2.03, 48, EDGE, 1.0, true)
	for i in range(1, 16):
		var v := Vector2.UP.rotated(TAU * i / 16.0)
		ci.draw_line(c + v * 16, c + v * (21 if i % 4 == 0 else 19), STEP_INK, 1.0, true)
	ci.draw_string(font, c + Vector2(-8, -11), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 11, AMBER)
	for i in 4:
		var v := Vector2.UP.rotated(PI * 0.5 * i)
		var tip := c + v * (10.0 if i == 0 else 14.0)
		var base := c + v * 3.0
		var side := v.orthogonal() * 3.0
		var color := AMBER if i == 0 else INK
		ci.draw_colored_polygon(PackedVector2Array([c, base + side, tip]), color)
		ci.draw_colored_polygon(PackedVector2Array([c, base - side, tip]), Color(color, 0.46))


static func scale_bar(ci: CanvasItem, at: Vector2, length: float) -> void:
	var box := Rect2(at, Vector2(length, 5))
	ci.draw_rect(box.grow(1), SHADE)
	ci.draw_rect(box, STEP_INK)
	for i in range(1, DIVISIONS, 2):
		var x0 := roundf(i * length / DIVISIONS)
		var x1 := roundf((i + 1) * length / DIVISIONS)
		ci.draw_rect(Rect2(at + Vector2(x0, 1), Vector2(x1 - x0, 3)), SHADE)
