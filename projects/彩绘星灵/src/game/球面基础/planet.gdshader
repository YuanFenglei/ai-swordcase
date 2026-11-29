shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float radius = 40.0;
uniform bool show_grid = false;
varying vec3 local_point;
void vertex() { local_point = VERTEX; }
void fragment() {
	vec3 n = normalize(local_point);
	float pattern = sin(n.x * 9.0 + sin(n.z * 7.0)) + cos(n.y * 12.0 + n.x * 4.0) * 0.65 + sin(n.z * 16.0 + n.y * 5.0) * 0.3;
	vec3 low = vec3(0.085, 0.24, 0.31);
	vec3 land = vec3(0.27, 0.56, 0.51);
	vec3 high = vec3(0.57, 0.68, 0.60);
	vec3 color = mix(low, land, smoothstep(-0.65, -0.25, pattern));
	color = mix(color, high, smoothstep(0.4, 1.4, pattern));
	float detail = sin(local_point.x * 1.8) * sin(local_point.y * 1.5) * sin(local_point.z * 1.9);
	color *= 0.96 + detail * 0.04;
	float contour = 1.0 - smoothstep(0.015, 0.045, abs(fract(pattern * 2.0) - 0.5));
	color = mix(color, vec3(0.61, 0.81, 0.69), contour * 0.18);
	if (show_grid) {
		vec2 grid_uv = vec2(atan(n.z,n.x), asin(clamp(n.y,-1.0,1.0))) * radius / 5.0;
		vec2 line = abs(fract(grid_uv + 0.5) - 0.5) / max(fwidth(grid_uv), vec2(0.001));
		float grid = 1.0 - min(min(line.x,line.y),1.0);
		color = mix(color, vec3(0.7,0.94,0.88), grid * 0.45);
	}
	ALBEDO = color;
	ROUGHNESS = 0.91;
}
