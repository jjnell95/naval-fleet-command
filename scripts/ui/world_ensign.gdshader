shader_type spatial;
render_mode cull_disabled, shadows_disabled, ambient_light_disabled, specular_disabled;

// A small piece of cloth, its hoist fixed to the staff. The game's clock
// holds every fold still during pause. The free end droops in a light wind.
global uniform float world_swell_time;
global uniform float world_daylight;
uniform vec2 apparent_wind = vec2(-5.0, 0.0);
uniform float flag_length = 0.31;
uniform int country = 0;
varying float fold;

void vertex() {
	float u = UV.x;
	float v = UV.y;
	float speed = length(apparent_wind);
	float taut = smoothstep(0.0, 9.0, speed);
	vec2 along = speed > 0.01 ? apparent_wind / speed : vec2(-1.0, 0.0);
	vec2 normal = vec2(-along.y, along.x);
	float t = world_swell_time * (2.5 + 0.42 * min(speed, 22.0));
	float wave = 9.5 * u - t + 0.55 * v + 0.41 * sin(4.0 * u - 0.66 * t);
	float angle = mix(1.26, 0.08, taut);
	float flap = u * (0.089 * sin(wave) + 0.035 * sin(wave * 1.82 + 2.3 * v));
	vec2 p = along * (u * cos(angle) - 0.03 * u * u) + normal * flap;
	float aspect = country == 1 ? 1.5 : (country == 2 ? 2.0 : 1.9);
	if (country == 3) {
		aspect = 27.0 / 16.0;
	} else if (country >= 4) {
		aspect = 1.5;
	}
	float h = -v / aspect - u * sin(angle) + 0.042 * u * sin(wave + 1.2);
	VERTEX = vec3(p.x, h, p.y) * flag_length;
	NORMAL = normalize(vec3(normal.x, 0.24 * cos(wave), normal.y));
	fold = 0.86 + 0.14 * cos(wave + 0.2) * sqrt(u);
}

vec3 american_flag(vec2 uv) {
	// Averages at a distance to avoid strobing as the ship turns.
	float row_width = fwidth(uv.y) * 13.0;
	float stripe = -sin(uv.y * 13.0 * PI);
	float white = smoothstep(-0.12, 0.12, stripe);
	white = mix(white, 0.46, smoothstep(0.3, 1.2, row_width));
	vec3 fabric = mix(vec3(0.66, 0.04, 0.055), vec3(0.96, 0.94, 0.87), white);
	vec2 canton = uv * vec2(2.5, 13.0 / 7.0);
	vec2 place = canton * vec2(6.0, 9.0);
	float stagger = mod(floor(place.y), 2.0);
	float spot = length(fract(place + vec2(stagger * 0.5, 0.0)) - 0.5);
	float dot_light = 1.0 - smoothstep(0.16, 0.32, spot);
	dot_light *= step(0.5 * stagger, place.x) * step(place.x, 6.0 - 0.5 * stagger);
	dot_light = mix(dot_light, 0.15, smoothstep(0.15, 0.85, fwidth(place.y)));
	vec3 blue = vec3(0.04, 0.085, 0.20) + vec3(0.81 * dot_light);
	fabric = mix(fabric, blue, step(canton.x, 1.0) * step(canton.y, 1.0));
	return fabric;
}

vec3 white_ensign(vec2 uv) {
	vec3 white = vec3(0.96, 0.94, 0.87);
	vec3 red = vec3(0.75, 0.047, 0.081);
	vec3 blue = vec3(0.022, 0.083, 0.245);
	vec2 p = uv * 2.0 - 0.5;
	float diagonal = abs(abs(p.x) - abs(p.y));
	float cross_bar = min(abs(2.0*p.x), abs(p.y));
	vec3 jack = mix(blue, white, step(diagonal, 0.12));
	jack = mix(jack, red, step(abs(abs(p.x) - abs(p.y) + 0.041*sign(p.x*p.y)), 0.05));
	jack = mix(jack, white, step(cross_bar, 0.17));
	jack = mix(jack, red, step(cross_bar, 0.10));
	vec3 ground = uv.x < 0.5 && uv.y < 0.5 ? jack : white;
	return mix(ground, red, step(min(abs(uv.x-0.5)*2.0, abs(uv.y-0.5)), 0.058));
}

vec3 italian_ensign(vec2 uv) {
	vec3 white = vec3(0.96, 0.95, 0.90);
	vec3 fabric = uv.x < 0.3333 ? vec3(0.0, 0.29, 0.10) :
		(uv.x < 0.6667 ? white : vec3(0.70, 0.032, 0.058));
	// A quartered shield within a gold cord under a naval crown, for the
	// four maritime republics. Work in fractions of the hoist about its centre.
	vec2 p = vec2((uv.x - 0.5) * 1.5, uv.y - 0.53);
	vec3 gold = vec3(0.70, 0.43, 0.07);
	// Straight sides, rounded into a point at the foot.
	float side = 0.125 * sqrt(max(0.0, 1.0 - pow(max(0.0, p.y) / 0.19, 2.2)));
	float edge = max(abs(p.x) - side, max(-0.15 - p.y, p.y - 0.19));
	if (edge < 0.0) {
		vec2 quarter = p - vec2(p.x < 0.0 ? -0.057 : 0.057, p.y < 0.0 ? -0.071 : 0.067);
		float bars = min(abs(quarter.x), abs(quarter.y));
		if (p.x < 0.0 && p.y < 0.0) {
			// A red field with a gold charge.
			fabric = length(quarter) < 0.034 ? gold : vec3(0.61, 0.021, 0.034);
		} else if (p.x >= 0.0 && p.y < 0.0) {
			fabric = bars < 0.014 ? vec3(0.70, 0.032, 0.058) : white;
		} else if (p.x < 0.0) {
			fabric = bars < 0.013 ? white : vec3(0.021, 0.081, 0.34);
		} else {
			fabric = bars < 0.013 ? white : vec3(0.61, 0.021, 0.034);
		}
		if (edge > -0.017 || min(abs(p.x), abs(p.y)) < 0.005) {
			fabric = gold;
		}
	}
	// Three towers stand on the band of the crown.
	float tower = abs(fract(p.x / 0.074 + 0.5) - 0.5);
	bool band = p.y < -0.163 && p.y > -0.198;
	bool towers = p.y <= -0.198 && p.y > -0.246 && tower < 0.30;
	if (abs(p.x) < 0.108 && (band || towers)) {
		fabric = gold;
	}
	return fabric;
}

vec3 japanese_ensign(vec2 uv) {
	// Sixteen rays spring from a disc half as deep as the hoist. Its centre is
	// a sixth of the hoist nearer the staff. A ray lies along each axis, and
	// the rays and the gaps between them are equally wide.
	vec2 p = vec2(uv.x * 1.5 - (0.75 - 1.0 / 6.0), uv.y - 0.5);
	float radius = length(p);
	float across = abs(fract(atan(p.y, p.x) / TAU * 16.0 + 0.5) - 0.5);
	// Blend each edge over one pixel, measured along the arc, so that the rays
	// neither shimmer at a distance nor leave a seam where the angle wraps.
	float pixel = max(length(fwidth(p)), 0.0001);
	float arc = (0.25 - across) * TAU / 16.0 * radius;
	float ray = clamp(arc / pixel + 0.5, 0.0, 1.0);
	float disc = clamp((0.25 - radius) / pixel + 0.5, 0.0, 1.0);
	return mix(vec3(0.96, 0.95, 0.90), vec3(0.70, 0.015, 0.045), max(ray, disc));
}

void fragment() {
	vec3 fabric;
	if (country == 1) {
		// The naval tricolour is a little wider at the fly.
		fabric = UV.x < 0.30 ? vec3(0.012, 0.064, 0.19) :
			(UV.x < 0.63 ? vec3(0.96, 0.95, 0.90) : vec3(0.77, 0.04, 0.076));
	} else if (country == 2) {
		fabric = white_ensign(UV);
	} else if (country == 3) {
		// The Norwegian naval ensign is 16 by 27. The outer tongues
		// and centre pennant taper beyond two square red fields.
		vec2 p = UV * vec2(27.0, 16.0);
		float y = abs(p.y - 8.0);
		float split = max(0.0, (p.x - 16.0) / 11.0);
		if (y > 2.0 * (1.0 - split) && y < 2.0 + 6.0 * split) {
			discard;
		}
		float cross_bar = min(abs(p.x - 8.0), y);
		fabric = cross_bar < 1.0 ? vec3(0.02, 0.052, 0.17) :
			(cross_bar < 2.0 ? vec3(0.96, 0.95, 0.90) : vec3(0.73, 0.034, 0.07));
	} else if (country == 4) {
		float distance_to_cross = abs(abs(UV.x - 0.5) - abs(UV.y - 0.5));
		fabric = mix(vec3(0.028, 0.13, 0.47), vec3(0.96, 0.95, 0.90),
			smoothstep(0.055, 0.073, distance_to_cross));
	} else if (country == 5) {
		fabric = italian_ensign(UV);
	} else if (country == 6) {
		fabric = japanese_ensign(UV);
	} else {
		fabric = american_flag(UV);
	}
	ALBEDO = fabric * fold * 0.63;
	EMISSION = fabric * fold * (0.065 + 0.32 * world_daylight);
	ROUGHNESS = 1.0;
}
