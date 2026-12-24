class_name MapSymbols
## NTDS symbology the way the classic naval command display drew it: an open frame in the identity
## colour whose shape carries identity and domain, with nothing inside it but the neutral's cross.
## No fill, no glow, no glyph. Strokes are 2 px and the symbol box is 16 px at 1x, independent of
## zoom, so a symbol never becomes a blob or a speck.
##
##   identity          air (open below)     surface     subsurface (open above)
##   friendly, allied  upper semicircle     circle      lower semicircle
##   hostile           chevron ^            diamond     chevron v
##   unknown           upper half-square    square      lower half-square
##   neutral           the friendly shapes with a small + in the middle
##
## A land installation is an X in the identity colour; a helicopter is its air frame with a short
## bar over it. Weapons in flight are small filled arrowheads (torpedoes a filled dot), sonobuoys a
## ringed dot. Graphic symbols (the platform's plan view tinted toward the identity colour) are the
## alternative the chart's symbol mode cycles to.

enum Frame { FRIENDLY, HOSTILE, UNKNOWN, NEUTRAL, ALLIED }

## Half the 16 px symbol box: where a frame's edge lies, for leaders and hit radii.
const RADIUS := 8.0
const STROKE := 2.0
const OWN_INK := Color8(64, 200, 255)
const OUTLINE := Color(0.01, 0.04, 0.10, 0.84)
## The fixed heading tick the scenario editor and preview draw; the chart draws velocity leaders.
const HEADING_TICK := 9.0
## Velocity leader: the distance covered in this much game time, clamped to this many pixels.
const LEADER_MINUTES := 6.0
const LEADER_MIN_PX := 6.0
const LEADER_MAX_PX := 48.0
const LEADER_MIN_KN := 0.5
## Hook: four corner brackets round a 24 px box.
const BRACKET_BOX := 24.0
const BRACKET_ARM := 7.0
## Graphic symbols: each plan view is greyed and brought to this brightness, whatever its art began
## at, with its light and dark parts spread this far either side (a draw modulate cannot go past
## white). It is then tinted this far toward the identity colour, so a dark hull still reads over
## deep water in its allegiance.
const GRAPHIC_LEVEL := 0.94
const GRAPHIC_SPREAD := 0.11
const GRAPHIC_TINT := 0.85
## Making symbols the chart has not drawn before is spread over frames: once a frame has spent this
## long on it (it always makes at least one), the rest draw as their NTDS frame until a later frame.
## Switching a busy plot to a graphic mode then never stalls one frame for every class on it.
const GRAPHIC_PREP_BUDGET_USEC := 4000
## Prepared symbols kept at most. Every platform at all three symbol sizes is about 420 entries and
## 9 MB; the cap only guards against a caller that asks for arbitrary sizes.
const GRAPHIC_CACHE_MAX := 512

static var _class_platforms: Dictionary = {}
static var _unit_strokes: Dictionary = {}  # Frame -> {domain -> PackedVector2Array} at scale 1
static var _own_frames: Dictionary[String, ArrayMesh] = {}
static var _graphics: Dictionary = {}  # "platform@px" -> Texture2D or null
static var _prep_frame := -1
static var _prep_usec := 0
static var deferred_graphics_frame := -1


static func frame_for_identity(identity: String) -> Frame:
	match identity:
		"HOSTILE":
			return Frame.HOSTILE
		"NEUTRAL":
			return Frame.NEUTRAL
		"FRIENDLY":
			return Frame.FRIENDLY
		"ALLIED":
			return Frame.ALLIED
	return Frame.UNKNOWN


## Rotorcraft carry a bar over their air frame. Read from the declared (or, for a contact, the
## reported) category, so a new data file needs no code change.
static func is_rotary(category: String) -> bool:
	var c := category.to_lower()
	return c.contains("helicopter") or c.contains("helo") or c.contains("rotary")


## Two-letter category abbreviation. The chart no longer prints it inside the frame; the scenario
## editor's palette list still uses it, and "H" tells draw_symbol a helicopter is meant.
static func category_glyph(category: String, domain: String) -> String:
	var c := category.to_lower()
	if domain == "air":
		if c.contains("early") or c.contains("aew"):
			return "E"
		if c.contains("electronic"):
			return "EA"
		if c.contains("patrol"):
			return "P"
		if c.contains("bomber"):
			return "B"
		if c.contains("helicopter") or c.contains("helo"):
			return "H"
		if c.contains("strike"):
			return "A"
		if c.contains("fighter"):
			return "F"
		return "AC"
	if domain == "subsurface":
		return "SN" if c.contains("nuclear") else "SS"
	if domain == "land":
		if c.contains("ballistic"):
			return "BM"
		if c.contains("surface-to-air") or c.contains("sam"):
			return "SA"
		if c.contains("drone"):
			return "DR"
		if c.contains("battery") or c.contains("missile"):
			return "CB"
		return "AB"
	if c.contains("carrier"):
		return "CV"
	if c.contains("cruiser"):
		return "CG"
	if c.contains("destroyer"):
		return "DD"
	if c.contains("frigate"):
		return "FF"
	if c.contains("corvette"):
		return "FS"
	if c.contains("replenish") or c.contains("auxiliar") or c.contains("support") or c.contains("logistic"):
		return "AO"
	if c.contains("merchant") or c.contains("bulk") or c.contains("tanker") or c.contains("civil"):
		return "M"
	return "SU"


## A contact's four-digit track number from its track id: "T1001" reads "1001". Only the trailing
## digits count, and only the last four of them.
static func track_number(track_id: String) -> String:
	var digits := ""
	for i in range(track_id.length() - 1, -1, -1):
		var ch := track_id[i]
		if ch < "0" or ch > "9":
			break
		digits = ch + digits
	if digits == "":
		return ""
	return "%04d" % int(digits.right(4))


## An own platform's track number, zero-padded to four digits.
static func own_track_number(n: int) -> String:
	return "%04d" % posmod(n, 10000) if n > 0 else ""


## Velocity leader length in pixels: the distance covered in LEADER_MINUTES at this speed and
## scale, clamped so a slow hull still shows its course and a jet does not cross the chart. Zero
## for something effectively stopped.
static func leader_px(speed_kn: float, px_per_nm: float) -> float:
	if speed_kn < LEADER_MIN_KN:
		return 0.0
	return clampf(speed_kn * LEADER_MINUTES / 60.0 * px_per_nm, LEADER_MIN_PX, LEADER_MAX_PX)


## The platform whose plan view stands for a contact of this reported class. Keyed on what the
## plot holds (short class name and category), never on the contact's hidden truth. Built from
## which platforms have plan art without loading any of it.
static func platform_for_class(known_class: String, known_category: String) -> String:
	if known_class == "":
		return ""
	if _class_platforms.is_empty():
		for spec: PlatformSpec in DataDB.all_platforms():
			if not PlatformArt.has_plan(spec.id):
				continue
			var key := "%s|%s" % [spec.short_name, spec.category]
			if not _class_platforms.has(key):
				_class_platforms[key] = spec.id
			if not _class_platforms.has(spec.short_name):
				_class_platforms[spec.short_name] = spec.id
	return _class_platforms.get("%s|%s" % [known_class, known_category], _class_platforms.get(known_class, ""))


## The NTDS symbol: frame only, in the identity colour. `rotary` adds the helicopter bar to an air
## frame. `domain` "land" draws the installation X whatever the frame.
static func draw_ntds(ci: CanvasItem, pos: Vector2, color: Color, frame: Frame, domain: String, rotary := false, scale := 1.0) -> void:
	var w := maxf(STROKE * minf(scale, 1.0), 1.5)
	if domain == "land":
		var x := 6.0 * scale
		ci.draw_line(pos + Vector2(-x, -x), pos + Vector2(x, x), color, w, true)
		ci.draw_line(pos + Vector2(-x, x), pos + Vector2(x, -x), color, w, true)
		return
	if frame == Frame.FRIENDLY and scale == 1.0 and color == OWN_INK and domain in ["surface", "air", "subsurface"]:
		ci.draw_mesh(_own_frame(domain), null, Transform2D(0.0, pos))
	else:
		var stroke: PackedVector2Array
		if scale == 1.0:
			# The chart draws hundreds of frames a draw at full size: each shape's stroke is made once
			# and moved into place (a translation adds exactly what the loop below adds).
			stroke = Transform2D(Vector2.RIGHT, Vector2.DOWN, pos) * _unit_stroke(frame, domain)
		else:
			stroke = frame_stroke(frame, domain, scale)
			for i in stroke.size():
				stroke[i] += pos
		# A narrow keyline leaves the middle hollow and separates the frame
		# from shallow water, route lines and bright terrain at the shoreline.
		ci.draw_polyline(stroke, Color(OUTLINE, color.a * OUTLINE.a), w + 2.4, true)
		ci.draw_polyline(stroke, color, w, true)
	if frame == Frame.NEUTRAL:
		# The cross sits in the frame's hollow: the circle's middle, or low under an air arc and
		# high over a subsurface one, a little smaller there.
		var round_frame := domain != "air" and domain != "subsurface"
		var arm := (2.5 if round_frame else 2.0) * scale
		var c := pos + Vector2(0.0, 0.0 if round_frame else (1.0 if domain == "air" else -1.0) * scale)
		var cw := w if round_frame else 1.5
		ci.draw_line(c + Vector2(-arm, 0.0), c + Vector2(arm, 0.0), color, cw, true)
		ci.draw_line(c + Vector2(0.0, -arm), c + Vector2(0.0, arm), color, cw, true)
	if rotary and domain == "air":
		var y := pos.y + (air_top(frame) - 3.0) * scale
		ci.draw_line(Vector2(pos.x - 5.0 * scale, y), Vector2(pos.x + 5.0 * scale, y), color, w, true)


## The frame's stroke, centred on the origin: an open polyline (a closed shape repeats its first
## point). Air and subsurface frames are shifted so their visual centre sits on the position.
static func frame_stroke(frame: Frame, domain: String, scale := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match frame:
		Frame.HOSTILE:
			if domain == "air":
				pts = PackedVector2Array([Vector2(-7.5, 4.5), Vector2(0.0, -6.0), Vector2(7.5, 4.5)])
			elif domain == "subsurface":
				pts = PackedVector2Array([Vector2(-7.5, -4.5), Vector2(0.0, 6.0), Vector2(7.5, -4.5)])
			else:
				pts = PackedVector2Array([Vector2(0.0, -8.5), Vector2(8.5, 0.0), Vector2(0.0, 8.5), Vector2(-8.5, 0.0), Vector2(0.0, -8.5)])
		Frame.UNKNOWN:
			if domain == "air":
				pts = PackedVector2Array([Vector2(-6.5, 3.5), Vector2(-6.5, -4.0), Vector2(6.5, -4.0), Vector2(6.5, 3.5)])
			elif domain == "subsurface":
				pts = PackedVector2Array([Vector2(-6.5, -3.5), Vector2(-6.5, 4.0), Vector2(6.5, 4.0), Vector2(6.5, -3.5)])
			else:
				pts = PackedVector2Array([Vector2(-6.5, -6.5), Vector2(6.5, -6.5), Vector2(6.5, 6.5), Vector2(-6.5, 6.5), Vector2(-6.5, -6.5)])
		_:
			# Friendly, allied and neutral share the round frames.
			if domain == "air":
				pts = _arc_at(Vector2(0.0, 3.5), 7.0, PI, TAU, 16)
			elif domain == "subsurface":
				pts = _arc_at(Vector2(0.0, -3.5), 7.0, 0.0, PI, 16)
			else:
				pts = _arc_at(Vector2.ZERO, 7.0, 0.0, TAU, 32)
				pts[pts.size() - 1] = pts[0]
	if scale != 1.0:
		for i in pts.size():
			pts[i] *= scale
	return pts


## `frame_stroke` at full size, made once per frame and domain. Shared: never modify it.
static func _unit_stroke(frame: Frame, domain: String) -> PackedVector2Array:
	var by_domain: Dictionary = _unit_strokes.get(frame, {})
	if by_domain.is_empty():
		_unit_strokes[frame] = by_domain
	var stroke: Variant = by_domain.get(domain)
	if stroke == null:
		stroke = frame_stroke(frame, domain)
		by_domain[domain] = stroke
	return stroke


## A full-strength own symbol has fixed colours and geometry. Submit its two
## strokes and four antialiasing edges together, in their original draw order.
## The helicopter bar and velocity leader still follow the individual unit.
static func _own_frame(domain: String) -> ArrayMesh:
	if _own_frames.has(domain):
		return _own_frames[domain]
	var stroke := _unit_stroke(Frame.FRIENDLY, domain)
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	_round_stroke(stroke, STROKE + 2.4, OUTLINE, vertices, colors, indices)
	_round_stroke(stroke, STROKE, OWN_INK, vertices, colors, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_own_frames[domain] = mesh
	return mesh


## The round frames use equal-length segments. Join adjacent normals at
## each vertex and taper the two edges and open ends as in draw_polyline.
static func _round_stroke(path: PackedVector2Array, width: float, ink: Color, vertices: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	const FEATHER := 1.25  # Godot 4.7 canvas antialiasing width
	var body := width * 0.5
	if width > 2.0 * FEATHER:
		body = remap(width, 2.0 * FEATHER, 4.0 * FEATHER, body, width - FEATHER * 0.5)
	var half := body * 0.5
	var fade := Color(ink, 0.0)
	var last := path.size() - 1
	var closed := path[0] == path[last]
	var start := 0 if closed else -1
	for i in range(start, last + 1 if closed else last + 2):
		var k := clampi(i, 0, last)
		var p := path[k]
		var a := path[k - 1 if k > 0 else last - 1].direction_to(p)
		var b := p.direction_to(path[k + 1 if k < last else 1])
		if not closed:
			if k == 0:
				a = b
			elif k == last:
				b = a
		var normal := (a + b).orthogonal() / (1.0 + a.dot(b))
		var cap := i != k
		if cap:
			p += a * (-FEATHER if i < 0 else FEATHER)
		var vertex := vertices.size()
		for offset: float in [-half - FEATHER, -half, half, half + FEATHER]:
			vertices.append(p + normal * offset)
			colors.append(fade if cap or absf(offset) > half else ink)
		if i == start:
			continue
		for j in 3:
			var n := vertex + j
			# Split each end corner from the opaque corner to the far transparent one.
			if (i == 0 and j == 0) or (cap and j == 2):
				indices.append_array(PackedInt32Array([n - 4, n, n + 1, n - 4, n + 1, n - 3]))
			else:
				indices.append_array(PackedInt32Array([n - 4, n, n - 3, n - 3, n, n + 1]))


## The top of an air frame, for the helicopter bar.
static func air_top(frame: Frame) -> float:
	match frame:
		Frame.HOSTILE:
			return -6.0
		Frame.UNKNOWN:
			return -4.0
	return -3.5


static func _arc_at(c: Vector2, r: float, from: float, to: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / float(steps))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## Compatibility entry point for the scenario editor and the mission preview: the NTDS frame plus,
## with `has_heading`, a short fixed heading tick (they have no speed to lead with). `glyph` is only
## read to recognise a helicopter ("H"); the font is unused. `dim` fades the symbol.
static func draw_symbol(ci: CanvasItem, pos: Vector2, color: Color, frame: Frame, domain: String,
		heading_deg: float, has_heading: bool, glyph: String, _font: Font, scale := 1.0, dim := false) -> void:
	var col := Color(color, color.a * (0.55 if dim else 1.0))
	draw_ntds(ci, pos, col, frame, domain, glyph == "H", scale)
	if has_heading:
		var h := Vector2(sin(deg_to_rad(heading_deg)), -cos(deg_to_rad(heading_deg)))
		ci.draw_line(pos + h * RADIUS * scale, pos + h * (RADIUS + HEADING_TICK) * scale, col, 1.0, true)


## The velocity leader: a 1 px line from the symbol's edge along the course.
static func draw_leader(ci: CanvasItem, pos: Vector2, course_deg: float, length_px: float, color: Color, edge_px := RADIUS) -> void:
	if length_px <= 0.0:
		return
	var h := Vector2(sin(deg_to_rad(course_deg)), -cos(deg_to_rad(course_deg)))
	ci.draw_line(pos + h * edge_px, pos + h * (edge_px + length_px), color, 1.0, true)


## A graphic symbol: the platform's plan view (bow toward +x in the art) turned to the course and
## `length_px` from bow to stern, tinted toward the identity colour. False when the platform has
## no art, or its symbol waits for a later frame's budget, so the caller draws its NTDS frame.
static func draw_graphic(ci: CanvasItem, pos: Vector2, platform_id: String, course_deg: float, length_px: float, color: Color) -> bool:
	var tex := graphic_texture_in_budget(platform_id, length_px)
	if tex == null:
		return false
	var tex_size := Vector2(tex.get_size())
	var s := length_px * PlatformArt.PLAN_MARGIN / maxf(tex_size.x, 1.0)
	var tint := Color.WHITE.lerp(Color(color, 1.0), GRAPHIC_TINT)
	tint.a = color.a
	ci.draw_set_transform(pos, deg_to_rad(course_deg) - PI * 0.5, Vector2(s, s))
	ci.draw_texture_rect(tex, Rect2(-tex_size * 0.5, tex_size), false, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


## graphic_texture within this frame's preparation budget: a symbol already made always comes back;
## one not made yet comes back null while this frame has spent GRAPHIC_PREP_BUDGET_USEC on others.
static func graphic_texture_in_budget(platform_id: String, length_px: float) -> Texture2D:
	var key := _graphic_key(platform_id, length_px)
	if _graphics.has(key):
		return _graphics[key]
	var frame := Engine.get_process_frames()
	if frame != _prep_frame:
		_prep_frame = frame
		_prep_usec = 0
	elif _prep_usec >= GRAPHIC_PREP_BUDGET_USEC:
		deferred_graphics_frame = frame
		return null
	var t0 := Time.get_ticks_usec()
	var tex := graphic_texture(platform_id, length_px)
	_prep_usec += Time.get_ticks_usec() - t0
	return tex


## The plan view prepared for one symbol size, once: resampled to twice the drawn size (the
## chart samples its mipmaps), greyed and lifted. Null for a platform with no plan art. Only the
## platform drawn is loaded, from its small import (PlatformArt.PLAN_IMPORT_LIMIT), and it is let
## go as soon as the symbol is made; only the symbol stays.
static func graphic_texture(platform_id: String, length_px: float) -> Texture2D:
	var key := _graphic_key(platform_id, length_px)
	if _graphics.has(key):
		return _graphics[key]
	var tex: Texture2D = null
	var plan := PlatformArt.plan(platform_id) if platform_id != "" else null
	var img := plan.get_image() if plan != null else null
	plan = null
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		var w := maxi(int(roundf(length_px * PlatformArt.PLAN_MARGIN * 2.0)), 8)
		var h := maxi(int(roundf(float(img.get_height()) * float(w) / float(img.get_width()))), 2)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
		_level_graphic(img)
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	if _graphics.size() >= GRAPHIC_CACHE_MAX:
		_graphics.erase(_graphics.keys()[0])  # the oldest
	_graphics[key] = tex
	return tex


## Greys the symbol and brings its hull to the common brightness. Measured on a thumbnail, so a
## carrier zoomed to life size costs no more than a boat.
static func _level_graphic(img: Image) -> void:
	var small := img.duplicate() as Image
	if small.get_width() > 64:
		small.resize(64, maxi(small.get_height() * 64 / small.get_width(), 2), Image.INTERPOLATE_BILINEAR)
	var values := PackedFloat32Array()
	var mean := 0.0
	for y in small.get_height():
		for x in small.get_width():
			var c := small.get_pixel(x, y)
			if c.a > 0.5:
				values.append((c.r + c.g + c.b) / 3.0)
				mean += values[-1]
	if values.is_empty():
		return
	mean = maxf(mean / values.size(), 0.01)
	var spread := 0.0
	for v in values:
		spread += (v - mean) * (v - mean)
	spread = maxf(sqrt(spread / values.size()), 0.01)
	# adjust_bcs gives 0.5 + (v * brightness - 0.5) * contrast: solve it for a line through the
	# hull's mean at the level wanted. The slope's floor keeps that contrast positive.
	var slope := maxf(GRAPHIC_SPREAD / spread, (GRAPHIC_LEVEL - 0.45) / mean)
	var contrast := 1.0 - 2.0 * (GRAPHIC_LEVEL - slope * mean)
	img.adjust_bcs(slope / contrast, contrast, 0.0)


static func _graphic_key(platform_id: String, length_px: float) -> String:
	return "%s@%d" % [platform_id, int(length_px)]


## Hook: four static corner brackets round a `box` px square, 2 px strokes, BRACKET_ARM arms.
static func draw_brackets(ci: CanvasItem, pos: Vector2, color: Color, box := BRACKET_BOX) -> void:
	var h := roundf(box * 0.5)
	var c := pos.round()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := c + Vector2(sx * h, sy * h)
			ci.draw_polyline(PackedVector2Array([corner + Vector2(-sx * BRACKET_ARM, 0.0), corner, corner + Vector2(0.0, -sy * BRACKET_ARM)]), color, STROKE)


## A hostile weapon closing on somebody: a thin ring that pulses outward.
static func draw_threat_ring(ci: CanvasItem, pos: Vector2, color: Color, t: float) -> void:
	var r := 12.0 + fmod(t * 14.0, 8.0)
	ci.draw_arc(pos, r, 0.0, TAU, 32, Color(color, 0.7 - (r - 12.0) / 8.0 * 0.6), 1.0, true)


## A weapon in flight: a small filled arrowhead along its course, or a filled dot for a torpedo.
static func draw_weapon(ci: CanvasItem, pos: Vector2, heading_deg: float, color: Color, torpedo: bool) -> void:
	if torpedo:
		ci.draw_circle(pos, 2.5, color, true, -1.0, true)
		return
	var f := Vector2(sin(deg_to_rad(heading_deg)), -cos(deg_to_rad(heading_deg)))
	var s := f.orthogonal()
	var head := PackedVector2Array([pos + f * 6.0, pos - f * 4.0 + s * 3.5, pos - f * 2.0, pos - f * 4.0 - s * 3.5])
	ci.draw_colored_polygon(head, color)
	head.append(head[0])
	ci.draw_polyline(head, color, 1.0, true)


## A ring keeps the listener distinct from a torpedo or a history dot.
static func draw_buoy(ci: CanvasItem, pos: Vector2, color: Color) -> void:
	ci.draw_circle(pos, 4.0, color, false, 1.0, true)
	ci.draw_circle(pos, 1.5, color, true, -1.0, true)


## Legend helper: one symbol with a caption beside it.
static func draw_key_entry(ci: CanvasItem, pos: Vector2, color: Color, frame: Frame, domain: String, rotary: bool, caption: String, font: Font, text_color: Color) -> void:
	draw_ntds(ci, pos, color, frame, domain, rotary)
	ci.draw_string(font, pos + Vector2(14.0, 4.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, text_color)


## The identity colour stays authoritative; shape distinguishes the ordnance type.
static func ordnance_segments(pos: Vector2, heading_deg: float, spec: WeaponSpec) -> PackedVector2Array:
	var f := Vector2(sin(deg_to_rad(heading_deg)), -cos(deg_to_rad(heading_deg)))
	var side := f.orthogonal()
	if spec.type in ["gun", "ciws"]:
		return PackedVector2Array([pos - f * 4.0, pos + f * 4.0])
	var points := PackedVector2Array()
	if spec.type in ["torpedo", "asw_rocket"]:
		var radius := 3.0 if spec.type == "torpedo" else 5.0
		for i in 12:
			points.append(pos + Vector2.from_angle(TAU * i / 12.0) * radius)
			points.append(pos + Vector2.from_angle(TAU * (i + 1) / 12.0) * radius)
		if spec.type == "torpedo":
			points.append(pos - f * 6.0)
			points.append(pos + f * 3.0)
			return points
	var outline := PackedVector2Array()
	if spec.type == "bomb":
		outline = PackedVector2Array([pos + f * 5.0, pos + side * 3.0, pos - f * 5.0, pos - side * 3.0])
	else:
		outline = PackedVector2Array([pos + f * 6.0, pos - f * 4.0 + side * 3.5, pos - f * 2.0, pos - f * 4.0 - side * 3.5])
	for i in outline.size():
		points.append(outline[i])
		points.append(outline[(i + 1) % outline.size()])
	if spec.type in ["sam", "aam"]:
		points.append(pos - side * 4.0)
		points.append(pos + side * 4.0)
	return points


## A round known only by a report: the outline of its broad kind, open where the kind is all there is.
static func threat_segments(pos: Vector2, r: ThreatReport) -> PackedVector2Array:
	var f := Vector2(sin(deg_to_rad(r.course_deg)), -cos(deg_to_rad(r.course_deg)))
	var side := f.orthogonal()
	var points := PackedVector2Array()
	if r.category == "torpedo" or not r.has_kinematics:
		for i in 12:
			points.append(pos + Vector2.from_angle(TAU * i / 12.0) * 3.0)
			points.append(pos + Vector2.from_angle(TAU * (i + 1) / 12.0) * 3.0)
		if r.has_kinematics:
			points.append_array([pos - f * 6.0, pos + f * 3.0])
		return points
	if r.category == "shell":
		return PackedVector2Array([pos - f * 4.0, pos + f * 4.0])
	var nose := pos + f * 6.0
	points.append_array([nose, pos - f * 4.0 + side * 3.5, nose, pos - f * 4.0 - side * 3.5])
	if r.category == "ballistic":
		points.append_array([pos - f * 7.0 + side * 3.5, pos - f * 7.0 - side * 3.5])
	elif r.category == "air_missile":
		points.append_array([pos - side * 4.0, pos + side * 4.0])
	return points


static func draw_ordnance(ci: CanvasItem, pos: Vector2, heading_deg: float, color: Color, spec: WeaponSpec) -> void:
	ci.draw_multiline(ordnance_segments(pos, heading_deg, spec), color, 1.0, true)


## A charted mine: a horned ball, or crossed out once it is cleared.
static func draw_mine(ci: CanvasItem, at: Vector2, col: Color, live: bool, r := 5.0) -> void:
	if not live:
		ci.draw_line(at - Vector2(r, r), at + Vector2(r, r), col, 1.0)
		ci.draw_line(at + Vector2(-r, r), at + Vector2(r, -r), col, 1.0)
		return
	ci.draw_circle(at, r * 0.65, col)
	if r > 3.5:
		for deg in [-150.0, -90.0, -30.0]:
			var horn := Vector2.from_angle(deg_to_rad(deg))
			ci.draw_line(at + horn * r * 0.6, at + horn * r * 1.25, col, 1.5)
