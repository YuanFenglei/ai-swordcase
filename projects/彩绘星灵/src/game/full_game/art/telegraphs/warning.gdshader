shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Analytic remake of the original outline -> advancing fill timing contract.
// UV contains local metres; all strokes stay INSIDE the damage footprint.
uniform int shape = 0;
uniform float radius = 2.1;
uniform float width = 0.65;
uniform float reach = 7.0;
uniform float angle = 0.872665;
uniform float gap = 1.134464;
uniform float progress = 0.0;
uniform float travel = -1.0;
uniform float opacity = 1.0;
uniform bool low_fx = false;
uniform bool cleanup_ring = false;
#include "res://full_game/art/telegraphs/enemy_ink.gdshaderinc"
void fragment() {
    vec2 p = UV;
    float r = length(p);
    float theta = abs(atan(p.x, p.y));
    float distance_field = r - radius;
    float fill_position = r / max(radius, 0.01);
    if (shape == 1) {
        distance_field = length(p - vec2(0.0, clamp(p.y, 0.0, reach))) - width;
        fill_position = clamp((p.y + width) / (reach + 2.0 * width), 0.0, 1.0);
    } else if (shape == 2) {
        distance_field = max(r - radius, sin(min(theta - angle, 1.570796)) * r);
    } else if (shape == 3) {
        distance_field = max(r - radius - width, sin(min(gap - theta, 1.570796)) * r);
        fill_position = r / (radius + width);
    } else if (shape == 4) {
        distance_field = abs(r - radius) - width;
        fill_position = (r - radius + width) / (2.0 * width);
    }
    // During release the contour belongs to the moving hit area itself.
    vec2 from_contact = p - vec2(0.0, travel);
    if (travel >= 0.0 && shape == 1) {
        distance_field = max(distance_field, length(from_contact) - width);
    } else if (travel >= 0.0 && shape == 3) {
        distance_field = max(distance_field, abs(r - travel) - width);
    }
    float aa = max(fwidth(distance_field), 0.008);
    if (distance_field > 0.0) { discard; }
    float inside = -distance_field;
    float ink_width = max(0.065, aa * 1.15);
    float rim_width = ink_width + max(0.09, aa * 1.30);
    float outline = 1.0 - smoothstep(ink_width, ink_width + aa, inside);
    float rim = 1.0 - smoothstep(rim_width, rim_width + aa, inside);
    float filled = 1.0 - smoothstep(progress, progress + 0.012, fill_position);
    if (progress >= 0.999) { filled = 1.0; }
    float front = (1.0 - smoothstep(0.0, 0.025, abs(fill_position - progress))) * step(0.01, progress);
    float hatch = smoothstep(0.73, 0.95, cos((p.x + p.y) * 8.0));
    if (low_fx) { hatch = 0.0; }
    vec3 colour = mix(graphite.rgb, ink.rgb, filled * (0.65 + hatch * 0.35));
    colour = mix(colour, paper.rgb, front * 0.90);
    float alpha = mix(0.16, 0.55, filled);
    alpha = max(alpha, front * 0.85);
    if (travel >= 0.0) {
        alpha = 1.0;
        colour = ink.rgb;
        if (shape == 1) {
            float facet = smoothstep(0.02, 0.09, (from_contact.y - abs(from_contact.x)) / width);
            colour = mix(colour, graphite.rgb, facet);
        }
    }
    // The non-damaging ground cleanup has a broken inner rim.
    float rim_light = cleanup_ring ? smoothstep(-0.15, 0.15, cos(theta * 12.0)) : 1.0;
    colour = mix(colour, mix(graphite.rgb, paper.rgb, rim_light), rim);
    colour = mix(colour, ink.rgb, outline);
    alpha = mix(alpha, 1.0, rim);
    ALBEDO = colour;
    ALPHA = alpha * opacity * smoothstep(0.0, aa, inside);
}
