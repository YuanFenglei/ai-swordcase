shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://full_game/art/telegraphs/enemy_ink.gdshaderinc"

uniform float aperture = 0.0;
uniform float portal_scale = 1.0;
uniform float release = 0.0;
uniform float ink_angle = 0.0;
uniform bool low_fx = false;
uniform bool reduce_flash = false;

void fragment() {
    vec2 p = UV / portal_scale;
    float r = length(p);
    float angle = atan(p.y, p.x + 0.00001) + ink_angle;
    float lobes = 0.11 * sin(3.0 * angle + 0.6) + 0.13 * cos(5.0 * angle)
                + 0.065 * sin(8.0 * angle - 0.7);
    float tear = smoothstep(0.0, 0.30, release);
    float edge = (1.33 + lobes + 0.09 * tear) * aperture - r;
    float aa = max(fwidth(r), 0.008);
    // The pool opens from the centre, leaving a broken brushstroke at the feet.
    float ragged = 0.27 * sin(2.0 * angle + release * 1.6) + 0.08 * sin(3.0 * angle);
    float hole = (1.23 + lobes + ragged) * tear * aperture;
    float coverage = smoothstep(0.0, aa, edge) * smoothstep(hole - aa, hole + aa, r);
    if (coverage < 0.005) { discard; }
    float rim = smoothstep(0.045, 0.07, edge) * (1.0 - smoothstep(0.10, 0.14, edge));
    float glint = smoothstep(-0.18, 0.30, cos(angle * 2.0 - aperture * 0.8));
    vec3 colour = mix(ink.rgb, reduce_flash ? graphite.rgb : paper.rgb, rim * glint);
    if (!low_fx) {
        float crescent = 1.0 - smoothstep(0.035, 0.095, abs(edge - 0.19 * aperture));
        colour = mix(colour, graphite.rgb, crescent * smoothstep(0.0, 0.7, sin(angle + 0.6)));
    }
    ALBEDO = colour;
    ALPHA = coverage * smoothstep(0.0, 0.08, aperture);
}
