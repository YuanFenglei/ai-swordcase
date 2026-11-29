shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, world_vertex_coords;

uniform sampler2D stroke_masks : filter_linear, repeat_disable;
uniform sampler2D terrain_heights : filter_linear, repeat_enable;
uniform vec3 planet_center = vec3(0.0);
uniform bool reduce_flash = false;

varying vec4 ink;
varying flat float kind;
varying flat float wetness;

float ground_height(vec3 up) {
	float edge = 0.5 / float(textureSize(terrain_heights, 0).y);
	vec2 uv = vec2(atan(up.z, up.x) / TAU + 0.5, clamp(acos(clamp(up.y, -1.0, 1.0)) / PI, edge, 1.0-edge));
	return textureLod(terrain_heights, uv, 0.0).r;
}

void vertex() {
	ink = COLOR;
	kind = floor(INSTANCE_CUSTOM.r * 8.0 + 0.5);
	wetness = INSTANCE_CUSTOM.g;
	if (kind == 3.0 || kind == 2.0) {
		vec3 center = MODEL_MATRIX[3].xyz - planet_center;
		vec3 up = normalize(VERTEX - planet_center);
		float radius = length(center) - ground_height(normalize(center)) + ground_height(up);
		VERTEX = planet_center + up * radius;
	}
}

// Same red-channel alpha atlas and layout as ground_dye.gdshaderinc: two 1024x512 sheets per row.
float atlas_mask(float sheet, float frame, vec2 size, vec2 uv) {
	vec2 origin = vec2(mod(sheet, 2.0), floor(sheet * 0.5)) * vec2(1024.0, 512.0);
	vec2 pixel = origin + vec2(mod(frame, 4.0), floor(frame * 0.25)) * size;
	pixel += clamp(uv * size, vec2(0.5), size - 0.5);
	return texture(stroke_masks, pixel / vec2(textureSize(stroke_masks, 0))).r;
}

float brush_film(vec2 uv, float style) {
	float x = uv.x;
	float swirl = step(3.5, style);
	float shift = mix((0.5 - x) * 0.46, 0.22 * x * x, swirl);
	vec2 bristles = vec2(x, uv.y * 0.73 + 0.135 + shift);
	// R1C1 for the blue strand, R4C1 for the yellow curl. A thin wet middle joins the rough edges.
	float mask = atlas_mask(7.0 * swirl, 11.0, vec2(256.0, 160.0), bristles);
	float bend = 0.05 * sin(x * 10.5 + swirl * 1.43) + 0.024 * sin(x * 23.0);
	float outer = abs(uv.y - 0.50 + bend);
	float width = 0.16 + 0.10 * mask + swirl * 0.03;
	float body = 1.0 - smoothstep(width * 0.58, width, outer);
	float rough = mask * (1.0 - smoothstep(0.15, 0.46, outer));
	float end_fade = smoothstep(0.01, 0.15, x) * (1.0 - smoothstep(0.84, 0.99, x));
	return max(body * 0.93, rough * 0.76) * end_fade;
}

float pigment_mask(vec2 uv, float style) {
	if (style == 1.0) {
		// Jet frame 3 is a round loaded tip with a narrow paint tail, cropped along the jet.
		return atlas_mask(12.0, 3.0, vec2(256.0), vec2(uv.x, uv.y * 0.34 + 0.33));
	}
	if (style == 2.0) {
		return atlas_mask(1.0, 11.0, vec2(256.0, 160.0), uv); // R1C4 splash
	}
	if (style == 3.0) {
		return atlas_mask(9.0, 11.0, vec2(256.0, 160.0), uv); // R5C2 broken wash outline
	}
	return brush_film(uv, style);
}

void fragment() {
	float mask = pigment_mask(UV, kind);
	if (mask < 0.025) {
		discard;
	}
	// Darker dilute edges and a narrow wet reflection, not a second solid outline or additive light.
	float film = smoothstep(0.08, 0.76, mask);
	float sheen = 0.0;
	if (!reduce_flash) {
		float level = pigment_mask(UV + vec2(-0.012, 0.021), kind);
		float rim = clamp(mask - level, 0.0, 1.0);
		sheen = wetness * (film * 0.035 + rim * 0.16);
	}
	ALBEDO = mix(ink.rgb * mix(0.71, 1.0, film), vec3(1.0), sheen);
	ALPHA = mask * ink.a;
}
