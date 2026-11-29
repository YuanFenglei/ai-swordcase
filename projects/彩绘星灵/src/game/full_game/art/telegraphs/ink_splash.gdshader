shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://full_game/art/telegraphs/enemy_ink.gdshaderinc"

uniform float release = 0.0;
uniform float ink_angle = 0.0;
uniform bool low_fx = false;
uniform bool reduce_flash = false;
varying float height_fraction;

void vertex() {
    height_fraction = VERTEX.y + 0.5;
    float rise = smoothstep(0.0, 0.28, release);
    float fall = smoothstep(0.35, 1.0, release);
    // Pinch the waist and let the tips curl out as they peel away.
    float h = height_fraction;
    VERTEX.xz *= 1.02 - 0.28 * sin(h * PI) + h * h * (0.45 + 0.25 * fall);
    VERTEX.y = 0.03 + h * (0.04 + 2.65 * rise) * (1.0 - 0.38 * fall) + 0.30 * fall;
}

void fragment() {
    float h = height_fraction;
    float angle = UV.x * TAU + ink_angle;
    float sweep = angle - 0.9 * h * h - release * 0.65;
    // Unequal lobes form hooked tips. Gaps widen from the foot up.
    float peaks = 0.5 + 0.5 * cos(5.0 * sweep + 0.70 * sin(2.0 * sweep));
    float top = 0.17 + (0.62 + 0.20 * cos(3.0 * sweep + 0.4)) * peaks * mix(0.34, 1.0, peaks);
    float bottom = smoothstep(0.22, 0.94, release) * (0.90 + 0.22 * sin(3.0 * angle));
    float edge = min(top - h, h - bottom);
    float aa = max(fwidth(edge), 0.009);
    float stroke = smoothstep(-aa, aa, edge);
    float bead = 0.0;
    if (!low_fx) {
        float lane = sweep + 0.11 - h * 0.17;
        vec2 d = vec2(sin(lane * 2.0) * 9.0, (h - 0.83 - 0.10 * sin(lane)) * 18.0);
        bead = (1.0 - smoothstep(0.65, 1.15, length(d))) * smoothstep(0.12, 0.32, release);
    }
    float alpha = max(stroke, bead) * smoothstep(0.0, 0.07, release)
                * (1.0 - smoothstep(0.60, 1.0, release));
    if (alpha < 0.005) { discard; }
    float facet = smoothstep(0.34, 0.80, sin(5.0 * sweep)) * smoothstep(0.03, 0.16, h);
    vec3 colour = mix(ink.rgb, graphite.rgb, facet * 0.85);
    float rim = (1.0 - smoothstep(aa, aa + 0.028, abs(top - h))) * facet;
    ALBEDO = mix(colour, reduce_flash ? graphite.rgb : paper.rgb, rim * stroke);
    ALPHA = alpha;
}
