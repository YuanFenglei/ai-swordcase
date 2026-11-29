// Original art colour, pollution and temporary paint are independent layers.
uniform bool environment_surface = false;
uniform float planet_radius = 1200.0;
uniform int restored_count = 0;
uniform vec4 restored_regions[12];
uniform float restored_visual_radii[12];
uniform vec4 planet_reveal = vec4(0.0, 0.0, 0.0, -1.0);
uniform float restoration_override = -1.0;
float environment_recovery(vec3 world_position) {
    if (!environment_surface) { return 1.0; }
    if (restoration_override >= 0.0) { return restoration_override; }
    if (planet_reveal.w >= 1.0) { return 1.0; }
    if (restored_count == 0 && planet_reveal.w <= 0.0) { return 0.0; }
    vec3 direction = normalize(world_position);
    vec3 surface_point = direction * planet_radius;
    // Broad, stationary wash: a little irregularity follows the ground, not the camera.
    float grain = 0.70 * sin(dot(surface_point, vec3(0.61, 0.28, 0.32)))
        + 0.45 * sin(dot(surface_point, vec3(-0.35, 0.67, 0.72)));
    float result = 0.0;
    for (int i = 0; i < 12; i++) {
        if (i >= restored_count) { break; }
        float visual_radius = restored_visual_radii[i];
        if (visual_radius <= 0.0) { continue; }
        float chord_radius = 2.0 * planet_radius * sin(0.5 * visual_radius / planet_radius);
        float relative_distance = distance(surface_point, restored_regions[i].xyz) / chord_radius;
        result = max(result, 1.0 - smoothstep(24.0 / 34.0, 1.0, relative_distance + grain * 0.03));
    }
    if (planet_reveal.w > 0.0) {
        // Unit-sphere chord distance reaches 2 at the antipode. Carry the
        // soft edge past that point before the full-colour hold begins.
        float front = planet_reveal.w * 2.22;
        float chord = max(0.0, distance(direction, planet_reveal.xyz) + grain * 0.018);
        result = max(result, 1.0 - smoothstep(max(0.0, front - 0.20), front, chord));
    }
    return result;
}

float environment_paint_visibility(vec3 world_position) {
    if (!environment_surface) { return 0.0; }
    if (restoration_override >= 0.0) { return 1.0 - restoration_override; }
    vec3 surface_point = normalize(world_position) * planet_radius;
    float result = 1.0;
    for (int i = 0; i < 12; i++) {
        if (i >= restored_count) { break; }
        float chord_radius = 2.0 * planet_radius * sin(0.5 * restored_regions[i].w / planet_radius);
        float edge = distance(surface_point, restored_regions[i].xyz) - chord_radius;
        result = min(result, smoothstep(0.0, 0.65, edge));
    }
    return result;
}

vec3 environment_tone(vec3 original, float recovery) {
    float value = dot(original, vec3(0.2126, 0.7152, 0.0722));
    vec3 polluted = vec3(clamp(value * 0.78 + 0.13, 0.13, 0.92));
    return mix(polluted, original, recovery);
}

vec3 environment_colour(vec3 original, vec3 world_position) {
    return environment_tone(original, environment_recovery(world_position));
}
