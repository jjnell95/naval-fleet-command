extends MeshInstance3D
## A bank between the camera and the sea. The full-screen sky still draws
## the high, thin veil. No map tiles, gameplay objects or per-cloud nodes.

const FIELD := preload("res://assets/ui/cloud_field.png")
const DENSITY_SCALE := 0.091
const SPAN_M := 300000.0

var _sky: ShaderMaterial
var tops := ShaderMaterial.new()
var _base_m := 1800.0
var _cover := 0.0
var _scale := 0.0


func _init(sky: ShaderMaterial) -> void:
	name = "CloudTops"
	_sky = sky
	_sky.set_shader_parameter("cloud_field", FIELD)
	tops.shader = preload("res://scripts/ui/world_cloud_tops.gdshader")
	tops.set_shader_parameter("cloud_field", FIELD)
	var plane := PlaneMesh.new()
	plane.size = Vector2(SPAN_M, SPAN_M)
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = tops
	visible = false


func set_weather(cover: float, base_m: float, wind: Vector2) -> void:
	_base_m = base_m
	_cover = cover
	_scale = DENSITY_SCALE / maxf(320.0, base_m)
	tops.set_shader_parameter("cloud_scale", _scale)
	tops.set_shader_parameter("cloud_cover", cover)
	tops.set_shader_parameter("cloud_wind", wind)


func set_light() -> void:
	for param: StringName in [&"sun_dir", &"sun_visible", &"cloud_light", &"cloud_shadow", &"dawn_light", &"horizon_color"]:
		tops.set_shader_parameter(param, _sky.get_shader_parameter(param))


## Camera-relative metres give a steady texture even when the view changes
## its floating origin. Four tiles also wrap the quarter-speed cirrus.
func place(eye: Vector3, origin_nm: Vector2, seconds: float) -> void:
	var above := smoothstep(-30.0, clampf(_base_m * 0.32, 90.0, 600.0), eye.y - _base_m)
	var at := Vector2(origin_nm.x, -origin_nm.y) * WorldPresentation.NM_TO_M
	var offset := ((at + Vector2(eye.x, eye.z)) * _scale).posmod(4.0)
	_sky.set_shader_parameter("cloud_origin", offset)
	_sky.set_shader_parameter("above_cloud", above)
	visible = _cover > 0.0 and eye.y > _base_m + 5.0
	if not visible:
		return
	position = Vector3(eye.x, _base_m, eye.z)
	tops.set_shader_parameter("cloud_origin", offset)
	tops.set_shader_parameter("weather_time", seconds)
	tops.set_shader_parameter("above_cloud", above * smoothstep(5.0, 65.0, eye.y - _base_m))
