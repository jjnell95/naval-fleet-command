class_name ModelStage
extends Control
## A self-contained inspection stage. Only the visible library runs a 3D viewport.
## Public catalogue models never reveal scenario contact identity.
signal spin_changed(enabled: bool)
signal framed()

# In comparison mode the two panels share one gesture and rotation clock.
var gesture_target: ModelStage
# Keep the last chosen layout through drags. Rotating past a particular
# angle must never move a plate out from under the player's pointer.
var framing_preset := "three_quarter"
var _fit_span := 0.0
var _viewport: SubViewport
var _container: SubViewportContainer
var _pivot: Node3D
var _model: Node3D
var _camera: Camera3D
var _id := ""
var _yaw := 0.5
var _pitch := 0.38
var _zoom := 13.5
var _dragging := false
var _spin := false
var _weapon := false
var _fallback: Texture2D
var _model_bounds := AABB()
var _backdrop: GradientTexture2D
var _footprint: MeshInstance3D

func _ready() -> void:
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_container = SubViewportContainer.new()
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_container.add_child(_viewport)
	var world := Node3D.new()
	_viewport.add_child(world)
	_backdrop = _radial_ramp(Color("8396a2"), Color("293746"), 0.72, 256)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = UITheme.COL_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfdae1")
	env.ambient_light_energy = 0.21
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("142535")
	sky_material.sky_horizon_color = Color("7296ae")
	sky_material.ground_bottom_color = Color("08111a")
	sky_material.ground_horizon_color = Color("39556b")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env_node.environment = env
	world.add_child(env_node)
	# A warm key separates deck levels; the raised back light picks out fins, masts and wings
	# as the viewer orbits onto their shadowed side. Only the key casts a shadow.
	for light_data in [
		[Vector3(-48, -35, 0), Color("fff2df"), 0.45, true],
		[Vector3(-26, 138, 0), Color("bad7ec"), 0.25, false],
		[Vector3(15, 28, 0), Color("d3e4ee"), 0.08, false],
	]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = light_data[0]
		light.light_color = light_data[1]
		light.light_energy = light_data[2]
		light.shadow_enabled = light_data[3]
		light.directional_shadow_max_distance = 50
		world.add_child(light)
	var matte := StandardMaterial3D.new()
	matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matte.albedo_texture = _radial_ramp(Color(0.04, 0.06, 0.08, 0.55), Color(0.04, 0.06, 0.08, 0), 0.5, 64)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = matte
	_footprint = MeshInstance3D.new()
	_footprint.mesh = plane
	_footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_footprint)
	_pivot = Node3D.new()
	world.add_child(_pivot)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.1
	_camera.far = 100
	world.add_child(_camera)
	resized.connect(_resize_view)
	visibility_changed.connect(_sync_visibility)
	_resize_view()
	_camera_pose()
	if not _id.is_empty():
		_load_model()
	_sync_visibility()

## Both studio surfaces use a small static texture on the compatibility renderer.
static func _radial_ramp(inner: Color, edge: Color, radius: float, pixels: int) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([inner, edge])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = pixels
	texture.height = pixels
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = texture.fill_from + Vector2(radius, 0.0)
	return texture

func show_asset(asset_id: String, weapon := false) -> void:
	if _id == asset_id and _weapon == weapon:
		return
	_id = asset_id
	_weapon = weapon
	_fallback = PlatformArt.beauty(asset_id, weapon)
	if is_node_ready():
		_load_model()
	queue_redraw()

func _load_model() -> void:
	_model_bounds = AABB()
	if _model != null:
		_pivot.remove_child(_model)
		_model.queue_free()
		_model = null
	var path := "res://assets/models/%s.glb" % _id
	if not _id.is_empty() and ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			_model = scene.instantiate() as Node3D
			_pivot.add_child(_model)
			var first := true
			for node: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
				var bounds := node.global_transform * node.get_aabb()
				_model_bounds = bounds if first else _model_bounds.merge(bounds)
				first = false
	_container.visible = _model != null
	_footprint.visible = _model_bounds.has_volume()
	if _footprint.visible:
		var extent := _model_bounds.size
		_footprint.scale = Vector3(extent.x * 1.22, 1.0, extent.z * 1.22 + extent.x * 0.08)
		_footprint.position = _model_bounds.get_center()
		_footprint.position.y = _model_bounds.position.y - extent.y * 0.06
	_camera_pose()
	_sync_visibility()
	queue_redraw()

func reset_view() -> void:
	framing_preset = "three_quarter"
	_yaw = 0.5
	_pitch = 0.38
	_zoom = 13.5
	set_spin(false)
	_camera_pose()

func set_view(preset: String) -> void:
	framing_preset = preset
	set_spin(false)
	match preset:
		"profile":
			_yaw = 0.0
			_pitch = 0.0
		"plan":
			_yaw = 0.0
			_pitch = PI / 2.0
		"front":
			_yaw = PI / 2.0
			_pitch = 0.0
		_:
			reset_view()
			return
	_camera_pose()

func set_spin(enabled: bool) -> void:
	if _spin != enabled:
		_spin = enabled
		spin_changed.emit(enabled)

func _sync_visibility() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() and _model != null else SubViewport.UPDATE_DISABLED
	if not is_visible_in_tree():
		_dragging = false

func _resize_view() -> void:
	_camera_pose()
	queue_redraw()

func _camera_pose() -> void:
	if _camera == null:
		return
	var centre := _model_bounds.get_center()
	var horizontal := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var toward_eye := horizontal * cos(_pitch) + Vector3.UP * sin(_pitch)
	# The projected up direction remains defined directly overhead in the plan view.
	var screen_up := Vector3.UP * cos(_pitch) - horizontal * sin(_pitch)
	_camera.position = centre + toward_eye * 25.0
	_camera.look_at(centre, screen_up)
	# Project the bounds into this camera's axes. A tall gun mount and a long ship must
	# both fit the stage, including after orbiting or changing to a plan/profile view.
	var aspect := maxf(size.x / maxf(size.y, 1.0), .1)
	if _model_bounds.size == Vector3.ZERO:
		_fit_span = _zoom / maxf(aspect, 1.0)
		_camera.size = _fit_span
		framed.emit()
		return
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	var rotation := _camera.global_basis.inverse()
	for i in 8:
		var point := rotation * _model_bounds.get_endpoint(i)
		minimum = minimum.min(Vector2(point.x, point.y))
		maximum = maximum.max(Vector2(point.x, point.y))
	var extent := maximum - minimum
	_fit_span = maxf(extent.y, extent.x / aspect) * 1.18 * (_zoom / 13.5)
	_camera.size = _fit_span
	framed.emit()


func follow_view(stage: ModelStage) -> void:
	framing_preset = stage.framing_preset
	_yaw = stage._yaw
	_pitch = stage._pitch
	_zoom = stage._zoom
	_camera_pose()


## Models are built nose along X. Use the class length to undo each
## mesh's normalisation. The orthographic camera size is its vertical span.
func fitted_scale(length_m: float) -> float:
	if _model_bounds.size.x <= 0.0 or size.y <= 0.0:
		return 0.0
	return _fit_span * length_m / (_model_bounds.size.x * size.y)


func reset_framing() -> void:
	_camera_pose()
	_sync_visibility()


func use_scale(metres_per_pixel: float, length_m: float) -> float:
	var own_scale := fitted_scale(length_m)
	var scale_m := metres_per_pixel if own_scale > 0 and metres_per_pixel > 0 else own_scale
	_camera.size = _fit_span * (scale_m / own_scale if own_scale > 0 else 1.0)
	# A linked pair only needs to render when a camera, model or scale changes.
	if _model != null and is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return scale_m


func _gui_input(event: InputEvent) -> void:
	var driver: ModelStage = gesture_target if gesture_target != null else self
	driver._gesture(event)


func _gesture(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.double_click:
				reset_view()
			accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * (0.90 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.10), 7.5, 24.0)
			_camera_pose()
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_yaw -= event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.006, -0.65, 1.54)
		set_spin(false)
		_camera_pose()
		accept_event()

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_frame(delta)
	Debug.time_add("ui/model_stage", Time.get_ticks_usec() - t0)


func _process_frame(delta: float) -> void:
	if not is_visible_in_tree() or _model == null:
		return
	# During a search with no results only the pinned panel is visible.
	# Let it keep the single rotation clock moving.
	if gesture_target != null:
		if not gesture_target.is_visible_in_tree():
			gesture_target._advance_view(delta)
		return
	_advance_view(delta)


func _advance_view(delta: float) -> void:
	if _dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
	if _spin and not _dragging:
		_yaw += delta * 0.18
		_camera_pose()

func _draw() -> void:
	draw_texture_rect(_backdrop, Rect2(Vector2.ZERO, size), false)
	# The fixed graticule lines up with the framing centre in the orthographic views.
	var line := Color(0.80, 0.88, 0.94, 0.07)
	for x in range(int(size.x / 2) % 48, int(size.x), 48):
		draw_line(Vector2(x, 0), Vector2(x, size.y), line)
	for y in range(int(size.y / 2) % 48, int(size.y), 48):
		draw_line(Vector2(0, y), Vector2(size.x, y), line)
	if _model == null and _fallback != null:
		var s := minf(size.x / _fallback.get_width(), size.y / _fallback.get_height())
		var wh := _fallback.get_size() * s
		draw_texture_rect(_fallback, Rect2((size - wh) / 2, wh), false)
