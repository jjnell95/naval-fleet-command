shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Short-range occlusion under the wings, cabin and tyres. Soft enough to
// combine with the sun shadow map when the full observer has it enabled.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float falloff = max(0.0, 1.0 - dot(p, p));
	ALBEDO = vec3(0.006, 0.012, 0.021);
	ALPHA = COLOR.a * falloff * falloff;
}
