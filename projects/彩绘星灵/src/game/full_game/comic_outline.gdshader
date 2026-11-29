shader_type spatial;
render_mode unshaded, cull_front;
#include "res://full_game/stele_visibility.gdshaderinc"
varying vec3 world_position;
uniform vec4 ink : source_color = vec4(0.06,0.06,0.08,1.0);
uniform float width_pixels = 1.6;
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec4 view = MODELVIEW_MATRIX * vec4(VERTEX,1.0);
    // Wider shells sit behind narrow ones in both reverse-Z and Compatibility.
    view.z -= width_pixels * 0.002;
    vec4 clip = PROJECTION_MATRIX * view;
    vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
    vec2 direction = (PROJECTION_MATRIX * vec4(n,0.0)).xy;
    direction /= max(length(direction),0.001);
    clip.xy += direction * width_pixels * 2.0 / VIEWPORT_SIZE * clip.w;
    POSITION = clip;
}
void fragment() {
    if (hides_stele_pixel(world_position, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) { discard; }
    ALBEDO = ink.rgb;
}
