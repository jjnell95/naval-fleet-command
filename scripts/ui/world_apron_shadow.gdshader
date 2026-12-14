shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Each deck mask is black beyond the ship. Even when an aircraft's
// wing projects over the sea its shadow must stop at the deck edge.
uniform sampler2D deck_mask : hint_default_white, filter_linear, repeat_disable;
uniform bool afloat = false;
uniform mat4 world_to_deck;
varying vec2 deck_uv;

void vertex() {
	deck_uv = (world_to_deck * (MODEL_MATRIX * vec4(VERTEX, 1.0))).xz;
}

// Short-range occlusion under the wings, cabin and tyres. Soft enough to
// combine with the sun shadow map when the full observer has it enabled.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float falloff = max(0.0, 1.0 - dot(p, p));
	ALBEDO = vec3(0.006, 0.012, 0.021);
	float cover = afloat ? texture(deck_mask, deck_uv).r : 1.0;
	ALPHA = COLOR.a * falloff * falloff * cover;
}
