shader_type canvas_item;
render_mode unshaded;

uniform bool animate_wind = true;
uniform vec2 portrait_fit = vec2(1.0);

vec2 frame_art(vec2 uv) {
	if (portrait_fit.y >= 1.0) {
		return uv;
	}
	// On tall screens, preserve the kite and companions and extend the lower grass wash.
	const float grass_start = 0.85;
	const float transition = 0.2;
	float bend = grass_start * portrait_fit.y;
	float progress = clamp((uv.y - bend) / (1.0 - bend), 0.0, 1.0);
	float start_slope = (1.0 - bend) / ((1.0 - grass_start) * portrait_fit.y);
	float end_slope = (1.0 - 0.5 * transition * start_slope) / (1.0 - 0.5 * transition);
	float ease = min(progress / transition, 1.0);
	float eased = transition * ease * (1.0 - 0.5 * ease);
	float lower_grass = (progress * end_slope + eased * (start_slope - end_slope)) * (1.0 - grass_start);
	return vec2(0.5 + (uv.x - 0.5) * portrait_fit.x, min(uv.y / portrait_fit.y, grass_start) + lower_grass);
}

void fragment() {
	vec2 art_uv = frame_art(UV);
	vec2 source_uv = art_uv;
	if (animate_wind) {
		// Anchor the artwork except for the small painted leaf on the right.
		vec2 leaf_area = (art_uv - vec2(0.867, 0.245)) / vec2(0.039, 0.027);
		float leaf_mask = 1.0 - smoothstep(0.45, 1.0, length(leaf_area));
		source_uv += leaf_mask * vec2(sin(TIME * 1.22) * 0.004, cos(TIME * 1.57) * 0.003);
	}
	vec4 artwork = texture(TEXTURE, source_uv);
	float shade = smoothstep(0.78, 0.985, UV.y) * 0.74;
	COLOR = vec4(mix(artwork.rgb, vec3(0.090, 0.157, 0.174), shade), artwork.a);
}
