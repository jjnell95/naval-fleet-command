shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, fog_disabled, cull_disabled;
varying float facing;

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	float align = dot(normalize(eye), MODEL_MATRIX[0].xyz);
	facing = smoothstep(-0.05, 0.67, align) * exp(-length(eye) * 0.013);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = dot(p, p);
	float core = 1.0 - smoothstep(0.013, 0.063, d);
	float haze = exp(-5.0 * d) * (1.0 - smoothstep(0.72, 1.0, d));
	ALBEDO = vec3(0.94, 0.99, 1.0);
	ALPHA = facing * min(1.0, core + 0.31 * haze);
}
