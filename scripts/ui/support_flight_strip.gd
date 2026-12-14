class_name SupportFlightStrip
extends Control
## The reference viewer derives each flight option from the same fields
## as F3. A service crate is a one-time load. People travel per flight.

const BLUE := UITheme.COL_BLUE
const GOLD := UITheme.COL_BRASS
const INK := UITheme.COL_TEXT
const DIM := UITheme.COL_DIM
const GAP := 8.0

var options: Array[Array] = []


static func keywords(p: PlatformSpec) -> String:
	var words := ""
	if p.evacuation_seats > 0:
		words += " evacuate evacuation passengers"
	if p.airlift_capacity > 0:
		words += " airlift cargo crates"
	if p.rescue_seats > 0:
		words += " sea rescue pickup"
	return words


func describe(p: PlatformSpec) -> void:
	options.clear()
	if p.evacuation_seats > 0:
		options.append(["EVACUATE", RescueFlight.passengers(p.evacuation_seats), "Airfield to airfield"])
	if p.airlift_capacity > 0:
		var count := p.airlift_capacity
		options.append(["CARGO", "1 crate" if count == 1 else "%d crates" % count, "One service load"])
	if p.rescue_seats > 0:
		options.append(["RESCUE", RescueFlight.passengers(p.rescue_seats), "Pickup at sea"])
	custom_minimum_size = Vector2(152 * options.size() + GAP * (options.size() - 1), 80)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	if options.is_empty():
		return
	var span := (size.x + GAP) / options.size()
	for i in options.size():
		var entry: Array = options[i]
		var card := Rect2(roundf(i * span), 0, floorf(span - GAP), size.y)
		var accent := GOLD if entry[0] == "CARGO" else BLUE
		draw_rect(card, UITheme.COL_PANEL_DEEP)
		draw_rect(card.grow(-.5), UITheme.COL_BORDER_LIGHT, false, 1)
		draw_rect(Rect2(card.position, Vector2(3, card.size.y)), accent)
		var x := card.position.x + 13.0
		var y := floorf(card.get_center().y)
		if card.size.x >= 213:
			_icon(entry[0], Vector2(x + 20, y), accent)
			x += 52.0
		draw_string(UITheme.data_font(), Vector2(x, y - 16), entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, accent)
		draw_string(UITheme.ui_font(), Vector2(x, y + 8), entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, INK)
		draw_string(UITheme.ui_font(), Vector2(x, y + 27), entry[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DIM)


func _icon(job: String, c: Vector2, ink: Color) -> void:
	match job:
		"CARGO":
			var top := c + Vector2(0, -18)
			var east := c + Vector2(18, -10)
			var west := c + Vector2(-18, -10)
			var mid := c + Vector2(0, -2)
			var down := Vector2(0, 19)
			draw_polyline(PackedVector2Array([mid, east, top, west, mid, mid + down,
					east + down, east]), ink, 1.7, true)
			draw_polyline(PackedVector2Array([west, west + down, mid + down]), ink, 1.7, true)
			var band := east.lerp(mid, .46)
			draw_polyline(PackedVector2Array([west.lerp(top, .54), band, band + down]), ink, 2, true)
		"EVACUATE":
			for offset in [Vector2(-12, -3), Vector2(12, -3), Vector2(0, 4)]:
				var p: Vector2 = c + offset
				draw_circle(p + Vector2.UP * 10, 5, ink, true, -1, true)
				draw_arc(p + Vector2.DOWN * 10, 8, PI, TAU, 16, ink, 2, true)
		"RESCUE":
			draw_circle(c, 17, ink, false, 1.5, true)
			draw_circle(c, 11, ink, false, 1.5, true)
			for i in 4:
				var a := i * PI / 2 + PI / 4
				draw_arc(c, 14, a - .19, a + .19, 9, ink, 6, true)
