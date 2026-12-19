shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, fog_disabled;

#include "res://scripts/ui/world_horizon.gdshaderinc"

// Land for the world view: one static grid around the focus, lifted in the vertex stage from the
// region's presentation height raster and cut in the fragment stage to the chart's own coast.
// The coast comes from two masks WorldLand renders from the coastline polygons (a fine one near
// the focus, a coarse one out to the edge of the grid) or, outside the scenario's charted box,
// from the depth raster's own land. Everything here is plain texture reads and arithmetic, so the
// GL Compatibility renderer and the browser draw it as they draw anything else.

uniform sampler2D height_tex : filter_linear, repeat_disable;  // L8: height_m = scale * v^2
uniform sampler2D depth_tex : filter_linear, repeat_disable;   // L8: 0 is land
uniform sampler2D near_mask : filter_linear, repeat_disable;   // R: coastline coverage, G: island relief
uniform sampler2D far_mask : filter_linear, repeat_disable;
uniform sampler2D ramp_mask : filter_linear, repeat_disable;  // the same polygons, drawn coarse
uniform vec2 height_size = vec2(1024.0);
uniform vec2 uv_origin = vec2(0.5);      // raster uv at the grid centre
uniform vec2 uv_per_m = vec2(0.0);       // raster uv per metre east (+x) and per metre south (+z)
uniform vec2 centre_nm = vec2(0.0);
uniform float near_half_m = 22224.0;
uniform float far_half_m = 111120.0;
uniform vec4 charted_m = vec4(-1e9, -1e9, 1e9, 1e9); // x0, z0, x1, z1: polygons inside, raster outside
uniform float use_polygons = 1.0;
uniform float use_raster = 1.0;
uniform float height_scale_m = 6000.0;
uniform float base_m = 1.4;
uniform float min_inland_m = 10.0;
uniform vec3 col_beach : source_color = vec3(0.78, 0.70, 0.52);
uniform vec3 col_low : source_color = vec3(0.70, 0.58, 0.40);
uniform vec3 col_mid : source_color = vec3(0.60, 0.48, 0.33);
uniform vec3 col_high : source_color = vec3(0.50, 0.42, 0.34);
uniform vec3 col_rock : source_color = vec3(0.42, 0.36, 0.30);
uniform vec3 col_snow : source_color = vec3(0.92, 0.93, 0.95);
uniform float snow_line_m = 4000.0;
uniform float mid_m = 250.0;
uniform float high_m = 900.0;
uniform float ground_glow = 0.3;
uniform float haze_density = 0.0;
uniform vec3 rim_water : source_color = vec3(0.12, 0.13, 0.19);

varying vec3 v_local;
varying float v_height;
varying float v_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Value noise and its analytic gradient: vec3(value, d/dx, d/dy).
vec3 vnoise_d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = a - b - c + d;
	return vec3(a + k1 * u.x + k2 * u.y + k3 * u.x * u.y, du * vec2(k1 + k3 * u.y, k2 + k3 * u.x));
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

vec4 cubic(float v) {
	vec4 n = vec4(1.0, 2.0, 3.0, 4.0) - v;
	vec4 s = n * n * n;
	float x = s.x;
	float y = s.y - 4.0 * s.x;
	float z = s.z - 4.0 * s.y + 6.0 * s.x;
	float w = 6.0 - x - y - z;
	return vec4(x, y, z, w) * (1.0 / 6.0);
}

// A cubic B-spline through four bilinear reads: smooth hills from a coarse raster, no diamonds.
float bicubic(sampler2D t, vec2 uv, vec2 size) {
	vec2 inv = 1.0 / size;
	vec2 st = uv * size - 0.5;
	vec2 fxy = fract(st);
	st -= fxy;
	vec4 xc = cubic(fxy.x);
	vec4 yc = cubic(fxy.y);
	vec4 c = st.xxyy + vec2(-0.5, 1.5).xyxy;
	vec4 s = vec4(xc.xz + xc.yw, yc.xz + yc.yw);
	vec4 off = (c + vec4(xc.yw, yc.yw) / s) * inv.xxyy;
	float s0 = textureLod(t, off.xz, 0.0).r;
	float s1 = textureLod(t, off.yz, 0.0).r;
	float s2 = textureLod(t, off.xw, 0.0).r;
	float s3 = textureLod(t, off.yw, 0.0).r;
	float sx = s.x / (s.x + s.y);
	float sy = s.z / (s.z + s.w);
	return mix(mix(s3, s2, sx), mix(s1, s0, sx), sy);
}

bool charted(vec2 local) {
	return local.x >= charted_m.x && local.y >= charted_m.y && local.x <= charted_m.z && local.y <= charted_m.w;
}

float raster_land(vec2 local) {
	float d = textureLod(depth_tex, uv_origin + local * uv_per_m, 0.0).r;
	return 1.0 - smoothstep(0.8 / 255.0, 5.0 / 255.0, d);
}

// The coast from the polygons: the fine mask near the focus, the wide one beyond it.
float polygon_land(vec2 local) {
	vec2 near_uv = local / (2.0 * near_half_m) + 0.5;
	float edge = max(abs(near_uv.x - 0.5), abs(near_uv.y - 0.5));
	float far = 0.0;
	if (edge > 0.44) {
		far = textureLod(far_mask, local / (2.0 * far_half_m) + 0.5, 0.0).r;
	}
	if (edge < 0.49) {
		float near = textureLod(near_mask, near_uv, 0.0).r;
		return mix(near, far, smoothstep(0.44, 0.49, edge));
	}
	return far;
}

// How much of a point is land, 0..1, with the coast at one half.
float land_mask(vec2 local) {
	if (use_polygons > 0.5 && charted(local)) {
		return polygon_land(local);
	}
	return use_raster > 0.5 ? raster_land(local) : 0.0;
}

// The same, widened: hills rise over the first quarter mile or so inland instead of from the
// waterline. The ramp mask is the polygons drawn coarse, so one bilinear read is the blur.
float ground(vec2 local) {
	vec2 mask = textureLod(ramp_mask, local / (2.0 * far_half_m) + 0.5, 0.0).rg;
	float coverage = mask.r;
	float v = mask.g / max(coverage, 0.001);
	if (use_raster > 0.5) {
		if (use_polygons < 0.5 || !charted(local)) {
			coverage = raster_land(local);
		}
		// Most vertices are over water. The inland ramp is zero there, so
		// neither height nor either normal sample needs the cubic filter.
		if (coverage <= 0.5) {
			return base_m;
		}
		v = bicubic(height_tex, uv_origin + local * uv_per_m, height_size);
	} else if (!charted(local)) {
		return -2.0;
	}
	float h = max(height_scale_m * v * v, min_inland_m);
	if (use_raster < 0.5) {
		// The fine coast can only reduce coverage. The taper already puts
		// this vertex at its lowest point.
		if (coverage <= 0.25) {
			return -2.0;
		}
		// Match WorldLand.island_relief. Keep the ridge pattern fixed to the chart
		// while the grid follows the observer. Leave low-lying islets flat.
		vec2 p = centre_nm + local * vec2(1.0, -1.0) / 1852.0;
		float ridge = 0.73 + 0.14 * sin(3.0 * p.x + 2.2 * p.y)
			+ 0.09 * cos(5.1 * p.x - 3.8 * p.y) + 0.04 * sin(9.8 * p.x + 6.7 * p.y);
		h *= mix(1.0, ridge, smoothstep(60.0, 185.0, h));
		// Taper the last triangles below the waterline. Cutting through the
		// middle of a raised triangle leaves daylight under steep cliffs.
		coverage = min(coverage, polygon_land(local));
		float foot = mix(-2.0, base_m, smoothstep(0.25, 0.5, coverage));
		return foot + h * smoothstep(0.66, 1.0, coverage);
	}
	return base_m + h * smoothstep(0.5, 1.0, coverage);
}

void vertex() {
	vec2 local = VERTEX.xz;
	float h = ground(local);
	float e = max(60.0, length(local) * 0.01);
	float hx = ground(local + vec2(e, 0.0)) - h;
	float hz = ground(local + vec2(0.0, e)) - h;
	VERTEX.y = h;
	NORMAL = normalize(vec3(-hx, e, -hz));
	v_local = vec3(local.x, h, local.y);
	v_height = h;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_dist = distance(w, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 local = v_local.xz;
	float m = land_mask(local);
	if (m < 0.5 && (use_raster > 0.5 || v_height <= -1.95)) {
		discard;
	}
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float slope = 1.0 - n_world.y;
	float h = v_height;
	// Ground texture, world-anchored: a broad, faint variation and a fine grain that fades out with
	// distance before it can alias.
	float fine = 1.0 - smoothstep(1500.0, 9000.0, v_dist);
	float n1 = vnoise(local * 0.0021);
	float n2 = vnoise(local * 0.017 + 17.0);
	float mottle = (n1 - 0.5) * 0.18;
	vec2 g = vec2(0.0);
	if (fine > 0.0) {
		float n3 = vnoise(local * 0.09 + 3.0);
		mottle += ((n2 - 0.5) * 0.16 + (n3 - 0.5) * 0.09) * fine;
		g = vnoise_d(local * 0.05).yz * 2.6;
	}
	vec3 col = mix(col_low, col_mid, smoothstep(mid_m * 0.4, mid_m * 1.6, h + (n1 - 0.5) * mid_m));
	col = mix(col, col_high, smoothstep(high_m * 0.6, high_m * 1.5, h + (n2 - 0.5) * high_m * 0.4));
	col = mix(col, col_rock, smoothstep(0.28, 0.55, slope + (n2 - 0.5) * 0.15));
	float beach = (1.0 - smoothstep(0.52, 0.66, m)) * (1.0 - smoothstep(6.0, 22.0, h));
	col = mix(col, col_beach, beach);
	float snow = smoothstep(snow_line_m - 120.0, snow_line_m + 200.0, h + (n1 - 0.5) * 260.0) * (1.0 - smoothstep(0.45, 0.7, slope));
	col = mix(col, col_snow, snow);
	col *= 1.0 + mottle;
	// The grid stops at the edge of the chart. Gradually lose detail to the
	// same strip of atmosphere seen behind it. Snow receives less direct sun
	// and less specular light, so distant islands retain their contours.
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 skyline = world_skyline(ray);
	float aloft = smoothstep(150.0, 1050.0, CAMERA_POSITION_WORLD.y);
	float grazing = world_horizon_weight(-ray.y, aloft);
	vec3 backdrop = mix(rim_water, skyline, grazing);
	float limit = smoothstep(0.60, 0.98, max(abs(local.x), abs(local.y)) / far_half_m);
	vec3 haze = mix(mix(backdrop, skyline, 0.58), backdrop, limit);
	float through = exp(-v_dist * haze_density * 1.35) * (1.0 - limit);
	ALBEDO = col * (0.91 - snow * 0.19) * through;
	// Cool skylight keeps a low coast distinct from both the dark sea and
	// a lit airfield in the foreground at dawn. The horizon stays in haze.
	vec3 ambient = col * (0.27 + 0.52 * col) * ground_glow;
	ambient += col * vec3(0.126, 0.157, 0.217) * (1.0 - smoothstep(0.09, 0.31, ground_glow));
	EMISSION = mix(haze, ambient, through);
	ROUGHNESS = 0.94 - snow * 0.12;
	SPECULAR = 0.13 * through;
	// Detail bumps for the near ground, so a hillside a mile off is not a smooth plastic sheet.
	vec3 bumped = normalize(n_world + vec3(g.x, 0.0, g.y) * 0.06 * fine);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
}
