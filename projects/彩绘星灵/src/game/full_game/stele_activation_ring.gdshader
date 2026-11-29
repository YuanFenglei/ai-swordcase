shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform int lit_count = 0;
uniform float emphasis : hint_range(0.0, 1.0) = 0.25;
uniform vec4 dry_ink : source_color = vec4(0.92, 0.81, 0.65, 1.0);
uniform vec4 warm_ink : source_color = vec4(1.0, 0.60, 0.39, 1.0);
uniform vec4 cool_ink : source_color = vec4(0.68, 0.84, 0.96, 1.0);
uniform vec4 rim_ink : source_color = vec4(0.27, 0.19, 0.24, 1.0);

void fragment() {
	vec2 stroke = UV * 2.0 - 1.0;
	float grain = sin((stroke.x + UV2.x) * 13.0) * sin(stroke.y * 16.0);
	float radius = length(stroke) + grain * 0.023;
	float edge = max(fwidth(radius), 0.035);
	float alpha = 1.0 - smoothstep(0.96 - edge, 0.96 + edge, radius);
	float core = 1.0 - smoothstep(0.70 - edge, 0.78 + edge, radius);
	float lit = step(UV2.x + 0.5, float(lit_count));
	vec3 colour = mix(dry_ink.rgb, mix(warm_ink.rgb, cool_ink.rgb, UV2.y), lit);
	ALBEDO = mix(rim_ink.rgb, colour, core);
	ALPHA = alpha * mix(0.32, 0.96, lit) * emphasis;
}
