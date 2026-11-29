shader_type sky;
float hash(vec3 p) { return fract(sin(dot(p,vec3(127.1,311.7,74.7))) * 43758.5453); }
void sky() {
	vec3 d = normalize(EYEDIR);
	float band = pow(max(0.0, 1.0 - abs(d.y * 0.8 + d.x * 0.38 - 0.1)), 12.0);
	float clouds = 0.5 + 0.5 * sin(d.x * 19.0 + sin(d.z * 11.0)) * sin(d.y * 17.0 + d.z * 8.0);
	vec3 color = vec3(0.006,0.009,0.027) + band * mix(vec3(0.014,0.03,0.07),vec3(0.065,0.025,0.10),clouds);
	vec3 cell = floor(d * 420.0);
	vec3 center = fract(d * 420.0) - 0.5;
	float seed = hash(cell);
	float star = (1.0 - smoothstep(0.10,0.25,length(center))) * step(0.975,seed);
	color += star * mix(vec3(0.42,0.65,1.0),vec3(1.0,0.83,0.58),hash(cell+5.0)) * 2.5;
	COLOR = color;
}
