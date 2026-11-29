uniform sampler2D spray_masks : filter_nearest, repeat_disable;

float hero_fan_coverage(vec2 uv, int variant) {
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return 0.0; }
    float u = uv.x;
    float v = uv.y - 0.5;
    float phase = float(variant) * 2.0943951;
    float wave = sin(u * 11.0 + phase) * 0.055 + cos(u * 21.0 - phase * 1.3) * 0.025;
    float skew = (variant == 0 ? 0.045 : (variant == 1 ? -0.045 : 0.0)) * sin(u * 3.14159265);
    float centered = v - skew;
    float tip_lobe = variant == 0
        ? 0.055 * cos(centered * 16.0)
        : (variant == 1 ? 0.065 * sin(centered * 22.0 + 0.8) : 0.05 * cos(centered * 26.0));
    float max_u = clamp(0.992 - abs(centered) * 0.16 + tip_lobe * smoothstep(0.55, 1.0, u), 0.72, 1.0);
    if (u > max_u) { return 0.0; }
    float base_half = mix(0.42, 0.44, smoothstep(0.0, 0.25, u)) + wave * (centered >= 0.0 ? 1.0 : -0.6);
    float dist = abs(centered);
    if (dist <= base_half) {
        return 1.0 - smoothstep(max_u - 0.035, max_u, u) * 0.2;
    }
    return 1.0 - smoothstep(base_half, min(0.5, base_half + 0.055), dist);
}

float brush_coverage(vec2 rect_uv, vec4 shape, vec2 size, int kind) {
    float ratio = mix(shape.x, 1.0, clamp(rect_uv.x, 0.0, 1.0));
    vec2 uv = vec2(rect_uv.x, shape.y + (rect_uv.y - shape.y) / ratio);
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return 0.0; }
    if (shape.z >= 0.0) { return hero_fan_coverage(uv, int(round(shape.z))); }
    if (kind == 3 && length((uv - vec2(77.5/156.0,0.5))*vec2(1.0,size.y/size.x)) > 0.5) { return 0.0; }
    return texelFetch(spray_masks, ivec2(uv * size) + ivec2(0, kind * 160), 0).a;
}
