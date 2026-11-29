shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform bool reduce_flash = false;
uniform bool low_fx = false;

vec4 atlas_sample(float frame, vec2 coordinate) {
    vec2 origin = vec2(mod(frame, 4.0), floor(frame / 4.0));
    // Half-texel padding avoids bleeding into adjacent animation frames.
    vec2 safe_uv = clamp(coordinate, vec2(0.5 / 256.0), vec2(255.5 / 256.0));
    return texture(atlas, (origin + safe_uv) / vec2(4.0, 2.0));
}

void fragment() {
    float frame = clamp(UV2.x, 0.0, 7.0);
    float first = floor(frame);
    vec4 ink = atlas_sample(first, UV);
    if(!low_fx) { ink = mix(ink, atlas_sample(min(first + 1.0, 7.0), UV), fract(frame)); }
    if(UV2.y > 0.5) {
        // The circular stamp has a round pressed body, not an upright splash crown.
        float radius = length((UV - vec2(0.5)) * 2.0);
        float edge = 1.0 - smoothstep(0.90, 0.99, radius);
        float rim = smoothstep(0.62, 0.80, radius) * (1.0 - smoothstep(0.86, 0.98, radius));
        ink.a = max(ink.a * 0.38, edge * (0.32 + rim * 0.48));
        ink.rgb = mix(vec3(0.80), ink.rgb, 0.40);
    }
    if(ink.a < 0.015) { discard; }
    float ridge = smoothstep(0.30, 0.74, ink.a) * (1.0 - smoothstep(0.74, 1.0, ink.a));
    vec3 pigment = COLOR.rgb * mix(vec3(0.65), ink.rgb, 0.72);
    float grain = sin(UV.x * 118.0 + sin(UV.y * 17.0)) * 0.025;
    pigment *= 1.0 + (low_fx ? 0.0 : grain);
    if(!reduce_flash) { pigment = mix(pigment, COLOR.rgb, ridge * 0.18); }
    ALBEDO = clamp(pigment, vec3(0.0), vec3(1.0));
    ALPHA = ink.a * COLOR.a;
}
