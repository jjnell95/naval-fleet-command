shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// Foam for the strips WorldScene lays behind a hull: a churned lane of aerated water down the
// middle, pale turquoise under white foam, and the two arms of the wake along the edges. UV.x
// runs across the strip, UV.y is metres astern, and UV2 holds signed lateral metres and beam.
// Vertex colour carries lane offset, lane half-width, daylight and fade.
// The strip is laid flat and every vertex is lifted onto the swell here, so it rides the
// same water as the ocean mesh; a strip lifted only at its samples used to dip under every crest
// between them, and a carrier's wake, sampled about one swell apart, came out in patches.

#include "res://scripts/ui/world_swell.gdshaderinc"

uniform vec3 aerated : source_color = vec3(0.37, 0.65, 0.68);
uniform float float_m = 0.35;  // how far above the water the foam lies, against z-fighting

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += world_sea_height(w, CAMERA_POSITION_WORLD) + float_m - w.y;
	// A broad strip interpolates across the beam and can cut through a crest
	// between its edges. Bias depth along the view ray without shifting the
	// foam on screen. The stern stays attached and calm water gets no bias.
	vec3 ray = CAMERA_POSITION_WORLD - vec3(w.x, VERTEX.y, w.z);
	vec3 toward_eye = ray / max(length(ray), 0.01);
	float swell = (world_swell_a.x + world_swell_a.z) * smoothstep(7.0, 60.0, abs(UV2.x));
	float margin = min(8.0, UV.y * 0.34);
	VERTEX += toward_eye * min(margin, swell / max(abs(toward_eye.y), 0.12));
}

// The lattice noise is world_noise, hashed in integers: world_swell_time is mission seconds, and a
// float hash of the large cells the foam scrolls through hours in repeats row after row.
void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	vec2 p = vec2(UV2.x, UV.y) / max(UV2.y, 1.0);  // beam lengths across and astern
	float t = world_swell_time;
	float drift = world_noise(p * vec2(1.8, 0.75) - vec2(0.0, t * 0.13));
	vec2 eddy_uv = p * vec2(5.5, 3.0) - vec2(0.0, t * 0.35);
	float eddy = world_noise(eddy_uv + vec2(2.8, -1.5) * drift);
	float bubbles = world_noise(eddy_uv * 2.8 + vec2(2.2 * eddy, t * 0.11));
	// A broad blue-green wash opens from the stern. The drifting eddies carry broken
	// patches of white foam to its edges as the wake spreads.
	float wash_width = mix(0.93, 0.32, smoothstep(0.0, 260.0, UV.y));
	float wash = 1.0 - smoothstep(wash_width * 0.25, wash_width, across + (drift - 0.5) * 0.30);
	float arm_center = 0.76 + (drift - 0.5) * 0.18;
	// Short bow-shaped wave fronts fan out from the churning central lane.
	float wave_phase = p.y * 3.6 - abs(p.x) * 5.8 - t * 1.4 + drift * 2.0;
	float wave_detail = 1.0 - smoothstep(0.5, 2.2, fwidth(wave_phase));
	float froth = mix(0.22, smoothstep(0.34, 1.0, cos(wave_phase)), wave_detail);
	float arms = 1.0 - smoothstep(0.02, 0.17, abs(across - arm_center));
	arms *= 0.24 + 0.76 * smoothstep(0.24, 0.66, eddy);
	arms += (1.0 - smoothstep(0.42, 0.95, across)) * froth * smoothstep(0.08, 0.54, across) * 0.9;
	// Break up the wash at a metre scale, even across a very wide stern.
	// Fade the smaller ripples before they shimmer in a distant view.
	vec2 cell = vec2(UV2.x * 0.38, UV.y * 0.21 - t * 0.8) + vec2(eddy, drift) * 3.2;
	float detail = 1.0 - smoothstep(0.38, 1.2, max(fwidth(cell.x), fwidth(cell.y)));
	float froth_detail = (world_noise(cell) - 0.5) * detail;
	// Turbulence carries a finer white filament around the colder wash.
	// Fade the fine spray before its cells become smaller than a pixel.
	vec2 flow = vec2(UV2.x * 1.4, UV.y * 0.69 - t * 2.14);
	float micro = 1.0 - smoothstep(0.48, 1.25, max(fwidth(flow.x), fwidth(flow.y)));
	float spray = (world_noise(flow + vec2(bubbles, eddy) * 3.1) - 0.5) * micro;
	float vein = 1.0 - smoothstep(0.012, 0.19, abs(froth_detail - spray * 0.48));
	float field = 0.39 * eddy + 0.33 * bubbles + 0.28 * (0.5 + froth_detail)
		+ 0.35 * froth_detail + 0.5 * spray + 0.12 * (vein - 0.45) * detail;
	float fresh = 1.0 - smoothstep(0.0, 140.0, UV.y);
	float surface_foam = smoothstep(0.43 - fresh * 0.05, 0.74, field);
	// A distant pixel covers several patches. Average their light before they flicker.
	float footprint = max(fwidth(eddy_uv.x), fwidth(eddy_uv.y));
	surface_foam = mix(surface_foam, 0.45 + fresh * 0.15, smoothstep(0.35, 1.3, footprint));
	surface_foam += (1.0 - surface_foam) * 0.45 * (1.0 - smoothstep(0.0, 40.0, UV.y));
	surface_foam += (1.0 - surface_foam) * froth * 0.42;
	// Wake water streams off each transom. Allow the lanes to spread
	// and interleave as they run aft. Leave open water between the hulls.
	if (COLOR.r > 0.0) {
		float distance_out = abs(abs(p.x) - COLOR.r + (eddy - 0.5) * 0.056);
		float width = COLOR.g + 0.17 * p.y;
		float lane = 1.0 - smoothstep(max(0.0, width - 0.07), width + 0.036, distance_out);
		float joined = smoothstep(0.66, 3.35, p.y);
		wash = mix(lane, wash, joined);
		arms *= mix(lane, 1.0, joined);
	}
	float white = clamp(wash * surface_foam + arms * (0.16 + 0.69 * surface_foam), 0.0, 1.0);
	white *= 0.77 + 0.41 * froth_detail + 0.34 * spray;
	white += (1.0 - white) * vein * wash * detail * 0.29;
	ALBEDO = mix(aerated, vec3(1.0), white) * vec3(0.92, 0.95, 0.97) * COLOR.b;
	ALPHA = clamp(wash * 0.45 + white * 0.80, 0.0, 1.0) * COLOR.a * (1.0 - smoothstep(0.86, 1.0, across));
}
