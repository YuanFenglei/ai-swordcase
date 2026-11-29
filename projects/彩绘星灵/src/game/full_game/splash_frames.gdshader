shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://full_game/environment_state.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec2 grid = vec2(8.0, 1.0);
uniform vec2 frame_size = vec2(256.0, 160.0);
uniform bool reduce_flash = false;
uniform float frame_index = 0.0;
uniform float opacity = 0.94;
varying vec4 ink;
varying vec3 world_point;
void vertex() {
    ink = COLOR;
    world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    float paint_visibility = environment_paint_visibility(world_point);
    if (paint_visibility < 0.01) { discard; }
    if (any(lessThan(UV, vec2(0.0))) || any(greaterThan(UV, vec2(1.0)))) { discard; }
    float index = floor(frame_index + 0.5);
    vec2 cell = vec2(mod(index, grid.x), floor(index / grid.x));
    vec2 sample_uv = (cell + clamp(UV, 0.5 / frame_size, 1.0 - 0.5 / frame_size)) / grid;
    float alpha = texture(atlas, sample_uv).a;
    if (alpha < 0.025) { discard; }
    float rim = smoothstep(0.10, 0.75, alpha);
    vec3 pigment = ink.rgb * mix(0.72, 1.0, rim);
    float sheen = reduce_flash ? 0.0 : smoothstep(0.90, 1.0, alpha) * 0.08;
    ALBEDO = mix(pigment, vec3(1.0), sheen);
    ALPHA = alpha * ink.a * opacity * paint_visibility;
}
