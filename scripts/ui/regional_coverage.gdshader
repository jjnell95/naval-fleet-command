shader_type canvas_item;
// Regional radar discs in pane pixels. Overlapping discs tint once,
// with the same one-pixel feather on land and sea.
uniform vec3 coverage[16];
uniform int coverage_count = 0;
varying vec2 pane;

void vertex() {
	pane = VERTEX;
}

void fragment() {
	float covered = 0.0;
	for (int i = 0; i < 16; i++) {
		if (i >= coverage_count || covered >= 1.0) {
			break;
		}
		float edge = length(pane - coverage[i].xy) - coverage[i].z;
		covered = max(covered, clamp(0.5 - edge, 0.0, 1.0));
	}
	COLOR.rgb = mix(COLOR.rgb, vec3(180.0, 255.0, 180.0) / 255.0, 0.18 * covered);
}
