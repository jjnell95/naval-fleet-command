shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Foam for the strips WorldScene lays behind a hull: a churned lane of aerated water down the
// middle, pale turquoise under white foam, and the two arms of the wake along the edges. UV.x
// runs across the strip, UV.y is metres astern, and the vertex colour carries the fade and the
// daylight. The strip is laid flat and every vertex is lifted onto the swell here, so it rides the
// same water as the ocean mesh; a strip lifted only at its samples used to dip under every crest
// between them, and a carrier's wake, sampled about one swell apart, came out in patches.

#include "res://scripts/ui/world_swell.gdshaderinc"

uniform vec3 aerated : source_color = vec3(0.37, 0.65, 0.68);
uniform float float_m = 0.35;  // how far above the water the foam lies, against z-fighting

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += world_sea_height(w, CAMERA_POSITION_WORLD) + float_m - w.y;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float t = world_swell_time;
	float drift = vnoise(vec2(UV.x * 4.0, UV.y * 0.06 - t * 0.13));
	vec2 eddy_uv = vec2(UV.x * 12.0, UV.y * 0.23 - t * 0.35);
	float eddy = vnoise(eddy_uv + vec2(2.8, -1.5) * drift);
	float bubbles = vnoise(eddy_uv * 2.8 + vec2(2.2 * eddy, t * 0.11));
	// A broad blue-green wash opens from the stern. The drifting eddies carry broken
	// patches of white foam to its edges as the wake spreads.
	float wash_width = mix(0.90, 0.42, smoothstep(0.0, 360.0, UV.y));
	float wash = 1.0 - smoothstep(wash_width * 0.25, wash_width, across + (drift - 0.5) * 0.30);
	float arm_center = 0.78 + (drift - 0.5) * 0.22;
	float arms = 1.0 - smoothstep(0.02, 0.17, abs(across - arm_center));
	arms *= smoothstep(0.24, 0.66, eddy);
	float field = 0.66 * eddy + 0.34 * bubbles;
	float fresh = 1.0 - smoothstep(0.0, 140.0, UV.y);
	float surface_foam = smoothstep(0.41 - fresh * 0.07, 0.66, field);
	// A distant pixel covers several patches. Average their light before they flicker.
	float footprint = max(fwidth(eddy_uv.x), fwidth(eddy_uv.y));
	surface_foam = mix(surface_foam, 0.45 + fresh * 0.15, smoothstep(0.35, 1.3, footprint));
	surface_foam += (1.0 - surface_foam) * 0.38 * (1.0 - smoothstep(0.0, 34.0, UV.y));
	float white = clamp(wash * surface_foam + arms * (0.35 + 0.65 * surface_foam), 0.0, 1.0);
	ALBEDO = mix(aerated, vec3(1.0), white) * COLOR.rgb;
	ALPHA = clamp(wash * 0.42 + white * 0.78, 0.0, 1.0) * COLOR.a;
}
