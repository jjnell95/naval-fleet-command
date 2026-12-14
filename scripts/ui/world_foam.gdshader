shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

#include "res://scripts/ui/world_swell.gdshaderinc"
global uniform float world_daylight;

// The first ridge runs out from a white centre. The returning water
// churns a smaller ring inside it before both dissolve into the sea.
varying vec3 patch_state;
varying vec2 sample_at;

void vertex() {
	patch_state = INSTANCE_CUSTOM.xyz;
	float seconds = patch_state.x * 10.0;
	float radius = patch_state.y * (3.1 + 9.5 * sqrt(seconds) + seconds * 1.94);
	VERTEX.xz *= radius;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y = world_sea_height(w, CAMERA_POSITION_WORLD) + 0.25;
	sample_at = VERTEX.xz + vec2(patch_state.z * 315.0);
}

void fragment() {
	float age = patch_state.x;
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float flow = world_noise(sample_at * 0.153 - age * 1.8);
	float coarse = world_noise(sample_at * 0.49 + vec2(flow * 1.4, age * 1.7));
	float fine = world_noise(sample_at * 1.79 + coarse * 2.0);
	float grain = coarse * 0.48 + fine * 0.36 + flow * 0.16;
	float r = d + 0.16 * (flow - 0.5) + 0.08 * (coarse - 0.5);
	float front = 1.0 - smoothstep(0.012, 0.11, abs(r - 0.795));
	float inner = 1.0 - smoothstep(0.01, 0.065, abs(r - 0.59 + age * 0.13));
	float centre = 1.0 - smoothstep(0.13, 0.7, r);
	float wash = (0.3 + 0.7 * centre) * (1.0 - smoothstep(0.54, 0.84, r));
	float bubbles = smoothstep(0.29 + age * 0.17, 0.72, grain + centre * (0.4 - age * 0.46));
	float froth = clamp(wash * bubbles + (front + inner * 0.66) * (0.13 + 0.87 * bubbles), 0.0, 1.0);
	float fade = (1.0 - smoothstep(0.28, 1.0, age)) * (1.0 - smoothstep(0.89, 0.99, d));
	ALBEDO = mix(vec3(0.16, 0.52, 0.56), vec3(0.93, 0.97, 1.0), sqrt(froth)) * (0.23 + 0.77 * world_daylight);
	ALPHA = min(0.95, froth * 0.93 + wash * 0.33) * fade;
}
