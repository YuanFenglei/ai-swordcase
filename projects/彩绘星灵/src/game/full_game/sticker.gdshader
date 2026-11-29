shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://full_game/sticker.gdshaderinc"
void fragment() {
    vec4 pixel=sticker_pixel(UV);
    ALBEDO=pixel.rgb*sprite_tint.rgb;
    ALPHA=pixel.a*sprite_tint.a;
    ALPHA_SCISSOR_THRESHOLD=0.28;
}
