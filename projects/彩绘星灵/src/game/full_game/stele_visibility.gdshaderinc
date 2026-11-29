// A clear window around the player's feet through foreground stele surfaces.
uniform vec4 stele_focus = vec4(0.0);
bool hides_stele_pixel(vec3 point, vec3 camera, vec2 pixel) {
    if (stele_focus.w < 0.5) { return false; }
    vec3 axis = normalize(stele_focus.xyz - camera);
    vec3 offset = point - stele_focus.xyz;
    float along = dot(offset, axis);
    if (along > 0.7) { return false; }
    float radius = length(offset - along * axis);
    float keep = smoothstep(1.55, 2.7, radius);
    vec2 cell = mod(floor(pixel), 4.0);
    float threshold = (mod(cell.x * 2.0 + cell.y * 3.0, 4.0) * 4.0 + cell.x + 0.5) / 16.0;
    return keep < threshold;
}
