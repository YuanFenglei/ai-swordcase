shader_type spatial;
render_mode unshaded, cull_back;
uniform vec4 base_color : source_color = vec4(0.4, 0.8, 0.5, 1.0);

void fragment() {
	// View-space studio lighting keeps a readable wet volume on every side of the planet.
	// The normal comes from the closed 3D mesh, never from a billboard texture.
	vec3 n = normalize(NORMAL);
	vec3 key = normalize(vec3(-0.48, 0.68, 0.56));
	float diffuse = smoothstep(-0.45, 1.0, dot(n, key));
	float face = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	vec3 shaded = base_color.rgb * mix(0.34, 1.08, diffuse);
	shaded *= mix(0.69, 1.0, smoothstep(0.0, 0.5, face));
	vec3 halfway = normalize(key + normalize(VIEW));
	float specular = max(dot(n, halfway), 0.0);
	float broad_sheen = pow(specular, 9.0) * 0.14;
	float wet_glint = smoothstep(0.965, 0.99, specular) * 0.68;
	shaded = mix(shaded, mix(base_color.rgb, vec3(1.0), 0.76), broad_sheen);
	ALBEDO = mix(shaded, vec3(0.96, 1.0, 0.97), wet_glint);
}
