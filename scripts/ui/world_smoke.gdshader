shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

#include "res://scripts/ui/world_swell.gdshaderinc"

// UV.y stays in metres along the line of smoke. Each billow opens and
// thins in place. UV2 carries the local age and the upward-facing edge.
// No wall clock, so a paused frame keeps the same folds from either side.
void fragment() {
	float age = UV2.x;
	float across = UV.x * 2.0 - 1.0;
	float metres = UV.y;
	float footprint = fwidth(metres);
	float roll = world_noise(vec2(metres * 0.037, age * 1.8));
	vec2 p = vec2(metres * 0.115, across * 2.03);
	float lobes = world_noise(p + vec2(roll * 1.97, age * 2.2));
	float wisps = world_noise(vec2(p.x * 3.14, p.y * 2.9 - age * 3.1) + lobes * 1.85);
	wisps = mix(wisps, 0.5, smoothstep(1.4, 5.2, footprint));
	lobes = mix(lobes, 0.5, smoothstep(4.0, 16.0, footprint));
	float body = 0.21 * roll + 0.52 * lobes + 0.27 * wisps;
	float x = across + (roll - 0.5) * (0.26 + age * 0.32);
	float edge = clamp(0.28 + body * 0.89 - age * 0.1, 0.34, 1.05);
	float shape = 1.0 - smoothstep(edge * 0.19, edge, abs(x));
	shape *= 1.0 - smoothstep(0.82, 1.0, abs(across));
	float opaque = smoothstep(0.08 + age * 0.38, 0.68 + age * 0.12, body + (1.0 - age) * 0.1);
	float core = 1.0 - smoothstep(0.0, 0.44, abs(x));
	float tone = 0.74 + 0.32 * body + 0.078 * core + 0.16 * x * UV2.y;
	ALBEDO = COLOR.rgb * tone;
	ALPHA = clamp(COLOR.a * shape * (0.16 + 0.84 * opaque), 0.0, 1.0);
}
