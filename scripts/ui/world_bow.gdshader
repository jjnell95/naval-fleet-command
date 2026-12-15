shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// A patch of water under the ship. Its length and centre are measured at
// the waterline. Each RGB texel gives outer, inner and centre half-widths
// at a section from stern to stem. The wake strip takes over astern.
#include "res://scripts/ui/world_swell.gdshaderinc"

const float PATCH_LENGTH = 1.5;

global uniform float world_daylight;
global uniform vec4 world_sun_dir;

uniform sampler2D hull_sections : filter_linear, repeat_disable;
uniform float hull_beam = 15.0;
uniform float hull_speed = 0.0;
uniform float stem_offset = -1.0; // in beams, zero for a single stem, negative for unbaked art

varying vec2 v_hull; // metres in the hull frame, x forward, y starboard
varying vec2 v_water;
varying float v_length;
varying float v_sun_side;

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	v_hull = vec2(VERTEX.x * sx, VERTEX.z * sz);
	v_length = sx / PATCH_LENGTH;
	v_sun_side = dot(MODEL_MATRIX[2].xyz / sz, world_sun_dir.xyz) * world_sun_dir.w;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += world_sea_height(w, CAMERA_POSITION_WORLD) + 0.20 - w.y;
	v_water = w.xz + world_origin_offset;
}

void fragment() {
	float hl = v_length * 0.5;
	float x = v_hull.x;
	float y = abs(v_hull.y);
	float t = clamp(x / hl, -1.0, 1.0);
	vec3 breadth = texture(hull_sections, vec2(0.5 * t + 0.5, 0.5)).rgb * (0.5 * hull_beam);
	if (stem_offset < 0.0) {
		breadth = vec3(0.5 * hull_beam * (1.0 - pow(max(t, 0.0), 2.2)), 0.0, 0.0);
	}
	float outside = y - breadth.r;
	if (breadth.g > 0.0) {
		outside = max(outside, breadth.g - y);
		if (breadth.b > 0.0) {
			outside = min(outside, y - breadth.b);
		}
	}
	float stem = max(stem_offset, 0.0) * hull_beam;
	if (x > hl) {
		outside = length(vec2(x - hl, y - stem));
	} else if (x < -hl) {
		outside = length(vec2(-hl - x, max(outside, 0.0)));
	}

	// Ripples are carried by the moving sea. The wider pressure wave
	// follows the ship. Drop unresolved flecks at distant camera scales.
	float footprint = length(fwidth(v_water));
	float fine = 1.0 - smoothstep(0.24, 1.6, footprint);
	float n = world_noise(v_water * 0.33 + vec2(world_swell_time * 0.48, 0.0));
	float micro = world_noise(v_water * 1.7 - vec2(0.0, world_swell_time * 0.9));
	float flecks = mix(0.5, micro, fine);
	float swirl = world_noise(v_water * 0.092 + vec2(n, world_swell_time * 0.09));
	float away = max(outside, 0.0);
	float shade = exp(-away / (1.6 + 0.16 * hull_beam)) * (0.74 + n * 0.37);
	shade *= 0.53 - 0.18 * sign(v_hull.y) * v_sun_side;

	float speed = smoothstep(0.45, 8.5, hull_speed);
	float fast = clamp(hull_speed / 15.0, 0.0, 1.0);
	float fore = smoothstep(-0.45, 0.92, t);
	float disturbed = max(0.0, away + (n - 0.5) * 1.5 + (swirl - 0.5) * 2.1);
	float wash = exp(-disturbed / (0.64 + fast * 1.7)) * (0.54 + 0.82 * fore);
	// Break the two divergent crests into streaks behind each bow.
	float aft = max(hl - x, 0.0);
	float wave = 0.36 * aft;
	float d = abs(y - stem - wave);
	if (stem > 0.0) {
		d = min(d, abs(abs(stem - wave) - y) * 1.25);
	}
	float crest = max(d + 1.9 * (n - 0.5) + 3.3 * (swirl - 0.5), 0.0);
	float width = 0.82 + 0.043 * aft + fast * 0.5;
	float arm = exp(-crest / width - aft / (v_length * (0.38 + 0.42 * fast)));
	arm *= 1.0 - smoothstep(hl, hl + 1.8, x);
	float foam = (wash + arm * 1.46) * speed * smoothstep(-1.2, 0.08, outside);
	float bubbles = smoothstep(0.18, 0.84, 0.42 * flecks + 0.34 * n + 0.24 * swirl);
	float white = clamp(foam * (0.57 + 0.74 * bubbles) - 0.12 + (bubbles - 0.5) * 0.60, 0.0, 1.0);
	float froth = clamp(foam * (0.52 + 0.68 * bubbles), 0.0, 0.96);
	vec2 edge = abs(v_hull) / vec2(v_length * PATCH_LENGTH * 0.5, v_length * 0.25 + hull_beam * 1.5);
	float fade = 1.0 - smoothstep(0.76, 1.0, max(edge.x, edge.y));
	float light = 0.38 + 0.62 * world_daylight;
	vec3 spray = mix(vec3(0.24, 0.54, 0.60), vec3(0.92, 0.95, 0.96), white) * light;
	float opacity = froth + shade * (1.0 - froth);
	ALBEDO = mix(vec3(0.006, 0.026, 0.045) * light, spray, froth / max(opacity, 0.001));
	ALPHA = opacity * fade;
}
