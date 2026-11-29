shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://full_game/spray_mask.gdshaderinc"
uniform vec4 shape;
uniform vec2 mask_size;
uniform int kind;
void fragment() {
    float a = brush_coverage(UV, shape, mask_size, kind);
    COLOR = vec4(a, a, a, 1.0);
}
