shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Contact under the boots and the two runners. Retain this close shadow
// when the command pane is too small to warrant a sun shadow map.
uniform vec2 near_foot;
uniform vec2 far_foot;
uniform float resting;

float footprint(vec2 local, vec2 at) {
	vec2 delta = local - at;
	vec2 axis = vec2(-0.895, -0.445);
	vec2 across = vec2(-axis.y, axis.x);
	vec2 p = vec2(dot(delta, axis) / 0.24, dot(delta, across) / 0.14);
	return exp(-1.38 * dot(p, p));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(4.0, 3.0);
	float boots = max(footprint(p, near_foot), footprint(p, far_foot));
	vec2 q = max(abs(p) - vec2(0.69, 0.305), vec2(0.0));
	float pan = exp(-28.0 * dot(q, q));
	float runners = exp(-164.0 * pow(abs(abs(p.y) - 0.345), 2.0)) * (1.0 - smoothstep(0.74, 0.89, abs(p.x)));
	ALBEDO = vec3(0.003, 0.007, 0.012);
	ALPHA = max(0.66 * boots, (0.38 * pan + 0.25 * runners) * resting);
}
