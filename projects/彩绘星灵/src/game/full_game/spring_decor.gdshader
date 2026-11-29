shader_type spatial;
render_mode ambient_light_disabled, depth_draw_never;
#define SPRING_DECOR_PAINT
uniform vec3 meadow_tint = vec3(1.0);
#include "res://full_game/comic_surface.gdshaderinc"
