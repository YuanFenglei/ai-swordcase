shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://full_game/body.gdshaderinc"
void fragment() {
    vec4 pixel=painted_body_pixel(UV);
    ALBEDO=pixel.rgb;
    ALPHA=pixel.a;
    ALPHA_SCISSOR_THRESHOLD=0.28;
}
