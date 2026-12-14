shader_type canvas_item;
render_mode unshaded;

// A sparse near-camera rain curtain. It has no texture, particles or simulation state; the
// scenario supplies intensity and the presentation supplies a clock that stops during pause.
uniform float weather_time = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform float aspect = 2.0;
uniform float crosswind = 0.0;  // metres per second along the camera's right axis

// The lattice hash of world_swell.gdshaderinc, in integers. weather_time is mission seconds, so
// the cells a layer scrolls through number in the hundreds of thousands after a few hours; a float
// hash of such large cells gives neighbouring rows the same value and the rain becomes a comb.
float world_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n >> 8u) * (1.0 / 16777216.0);
}

// The pattern repeats every WRAP_CELLS rows, far more than a screen shows. The scroll is wrapped to
// that period, so a cell's position within itself keeps its precision however long the mission.
const float WRAP_CELLS = 1024.0;

float drops(vec2 p, float scale, float speed, float seed) {
	vec2 s = vec2(scale, scale * 0.3);
	float scroll = mod(weather_time * speed * s.y, WRAP_CELLS);
	// The two layers have slightly different apparent terminal speeds.
	float tilt = clamp(crosswind / (18.0 + 3.0 * speed), -0.75, 0.75);
	vec2 q = vec2((p.x - (p.y - 0.5) * tilt) * s.x, p.y * s.y - scroll);
	vec2 cell = floor(q);
	vec2 f = fract(q);
	cell.y = mod(cell.y, WRAP_CELLS);
	float random = world_hash(cell + seed);
	float x = 0.15 + world_hash(cell + seed + 3.0) * 0.7;
	float width = max(fwidth(q.x) * 0.75, 0.025);
	float streak = (1.0 - smoothstep(0.0, width, abs(f.x - x))) * smoothstep(0.05, 0.2, f.y) * (1.0 - smoothstep(0.45, 0.9, f.y));
	return streak * step(1.0 - intensity * 0.35, random);
}

void fragment() {
	vec2 p = UV * vec2(aspect, 1.0);
	float near = drops(p, 42.0, 1.5, 5.0);
	float far = drops(p, 84.0, 0.95, 17.0);
	COLOR = vec4(vec3(0.65, 0.73, 0.8) * (0.35 + daylight * 0.65), (near * 0.22 + far * 0.12) * intensity);
}
