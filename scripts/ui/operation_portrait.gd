extends PlatformPortrait
## A still from the observer. The fallback uses the ship's regular entry
## in the reference library, including in newly authored missions.

var _picture: Texture2D
var _loaded_id := ""


func _draw() -> void:
	var spec := shown_spec()
	var id := spec.id if spec != null else ""
	if id != _loaded_id:
		_loaded_id = id
		var path := "res://assets/ui/operations/" + id + ".webp"
		_picture = (load(path) as Texture2D) if not id.is_empty() and ResourceLoader.exists(path) else null
	if _picture == null or size.x < 1 or size.y < 1:
		super()
		return
	var image := _picture.get_size()
	var base := Color("091a28")
	var field := Rect2(Vector2.ZERO, size)
	draw_rect(field, base)
	# Fit the subject at every list height. A tall panel has space below
	# the scene to show the profile at a second angle.
	var height := minf(size.y, floorf(size.x * 0.56))
	var visible := Vector2(size.x, height)
	var source := visible * minf(image.x / visible.x, image.y / visible.y)
	draw_texture_rect_region(_picture, Rect2(Vector2.ZERO, visible), Rect2((image - source) * 0.5, source))
	var spare := size.y - height
	if spare > 34:
		var right := size.x - 16
		var y := height + (spare + 8) * 0.5
		var label := "%s   ·   %.0f m" % [spec.category.to_upper(), spec.length_m]
		var font := UITheme.data_font()
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var left := maxf(16, right - width)
		var tint := Color("b1cedb")
		draw_string(font, Vector2(left, y), label, HORIZONTAL_ALIGNMENT_LEFT, right - left, 12, tint)
		var profile := PlatformArt.profile(spec.id)
		if profile != null and left > 70:
			var scale_factor := minf((left - 34.0) / profile.get_width(), (spare - 7.0) / profile.get_height())
			var span := (profile.get_size() * scale_factor).floor()
			draw_texture_rect(profile, Rect2(14, height + (spare - span.y) * 0.5, span.x, span.y), false)
	draw_rect(field, Color("53778a"), false, 1.0)
