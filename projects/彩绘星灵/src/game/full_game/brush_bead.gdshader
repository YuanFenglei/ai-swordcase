shader_type spatial;
render_mode unshaded, depth_draw_never;
varying vec3 pigment;

void vertex() {
    pigment = COLOR.rgb;
}

void fragment() {
    // A small painted light ramp keeps airborne pigment legible against a shadowed wall.
    float light = smoothstep(-0.4, 0.95, dot(normalize(NORMAL), vec3(-0.4, 0.6, 0.69)));
    ALBEDO = mix(pigment * (0.61 + 0.39 * light), vec3(1.0), 0.08 * light * light);
}
