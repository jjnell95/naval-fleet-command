extends TextureRect
## Reusing canvas commands alone still shades every pixel and strokes every coast on
## every frame. Keep the result on the GPU until one of the three layers redraws.
## The grid, moving symbols, labels and pointer remain on the live map.

var _target := SubViewport.new()
var _chart := Control.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_target.disable_3d = true
	_target.gui_disable_input = true
	add_child(_target)
	_target.add_child(_chart)
	texture = _target.get_texture()
	# Swapping or expanding the views reparents the map. The parent can
	# resize before the viewport has reattached its canvas.
	_chart.tree_entered.connect(_fit)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


func add_layer(layer: Control) -> void:
	layer.draw.connect(_refresh)
	_chart.add_child(layer)


func _fit() -> void:
	if not _chart.is_inside_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	# Render at display resolution, even at a fractional UI scale. Layer positions
	# and view centres stay in exactly the same logical pixels as the moving plot.
	var pixels := get_viewport().get_stretch_transform() * get_global_transform_with_canvas()
	var top_left := pixels.origin.round()
	_target.size = Vector2i((pixels * size).round() - top_left).max(Vector2i(2, 2))
	# Round the texture bounds, never the projection. Stretching the chart to
	# the rounded dimensions would move the coast relative to the plot.
	pixels.origin -= top_left
	_target.canvas_transform = pixels
	_chart.size = size
	_refresh()


func _refresh() -> void:
	_target.render_target_update_mode = SubViewport.UPDATE_ONCE
