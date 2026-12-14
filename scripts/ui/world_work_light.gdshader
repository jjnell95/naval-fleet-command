shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_disabled, fog_disabled;

// Scattered light between the door and the deck. The actual spotlight
// illuminates opaque geometry. This narrow strip faces the observer.
void fragment() {
	float along = UV.y;
	float dx = abs(UV.x - 0.5) * 2.0;
	float radius = 0.046 + 0.92 * along;
	float column = max(0.0, 1.0 - dx * dx / (radius * radius));
	float glow = exp(-dx * dx * 138.0 - along * along * 1600.0);
	float scatter = column * (0.28 + 0.72 * (1.0 - along)) * (1.0 - smoothstep(0.76, 1.0, along));
	ALBEDO = vec3(1.0, 0.9, 0.74);
	ALPHA = 0.090 * scatter + 0.67 * glow;
}
