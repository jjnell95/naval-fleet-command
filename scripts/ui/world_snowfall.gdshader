shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

// Camera-facing flakes with world parallax. Subpixel flakes dim instead of
// blinking. Each fall speed descends a whole number of boxes in 2048 seconds.
uniform float extent;
uniform vec2 offset_m;
uniform float clock_s;
uniform float light;
uniform float ceiling_m;
varying float opacity;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xzy;
	float size = INSTANCE_CUSTOM.w;
	float phase = clock_s * (3.14159265 / 1024.0) * (340.0 + floor(seed.y * 260.0)) + seed.x * 6.2831853;
	vec3 point = seed * extent;
	point.xz += vec2(sin(phase), cos(phase)) * (0.05 + 0.16 * size);
	point.y -= clock_s * extent * (50.0 + floor(size * 80.0)) / 2048.0;
	vec3 centre = CAMERA_POSITION_WORLD + vec3(offset_m.x, 0.0, offset_m.y);
	vec3 relative = mod(point - centre + extent * 0.5, extent) - extent * 0.5;
	float d = length(relative);
	float altitude = relative.y + centre.y;
	float visible = smoothstep(0.5, 2.0, d) * (1.0 - smoothstep(extent * 0.28, extent * 0.495, d));
	visible *= smoothstep(0.0, 1.0, altitude) * (1.0 - smoothstep(ceiling_m - 10.0, ceiling_m, altitude));
	float width = mix(0.016, 0.068, size * size);
	float pixels = max(0.1, VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) * width * 0.5 / max(d, 0.25));
	float expand = max(1.0, 1.8 / pixels);
	opacity = visible * (0.62 + 0.36 * size) / (expand * expand);
	vec3 view = mat3(VIEW_MATRIX) * relative + VERTEX * (width * expand);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	ALBEDO = mix(vec3(0.44, 0.56, 0.70), vec3(0.96, 0.98, 1.0), light);
	ALPHA = opacity * (1.0 - smoothstep(0.09, 0.5, length(UV - 0.5)));
}
