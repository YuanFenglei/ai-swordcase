#include "res://full_game/environment_state.gdshaderinc"
uniform sampler2D art : source_color, filter_linear_mipmap;
uniform vec2 atlas = vec2(1.0);
uniform bool frame_blending = false;
uniform int next_frame = 0;
uniform float frame_weight = 0.0;
uniform sampler2D previous_art : source_color, filter_linear_mipmap;
uniform vec2 previous_atlas = vec2(1.0);
uniform int previous_frame = 0;
uniform int previous_next = 0;
uniform float previous_weight = 0.0;
uniform float action_weight = 1.0;
uniform vec4 ink_color : source_color = vec4(0.035,0.035,0.05,1.0);
uniform float sticker_width = 5.0;
uniform sampler2D local_dye : source_color, filter_nearest, repeat_disable;
uniform bool use_local_dye = false;
uniform bool dye_protected = false;
varying vec4 sprite_tint;
varying vec3 sticker_world_position;
void vertex() {
    sprite_tint = COLOR;
    sticker_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
vec4 premultiplied_mix(vec4 a, vec4 b, float weight) {
    float alpha=mix(a.a,b.a,weight);
    return vec4(mix(a.rgb*a.a,b.rgb*b.a,weight)/max(alpha,0.00001),alpha);
}
vec2 frame_uv(vec2 local, int frame, vec2 grid) {
    return (vec2(mod(float(frame),grid.x),floor(float(frame)/grid.x))+local)/grid;
}
vec4 animated_pixel(vec2 uv) {
    vec4 pixel=texture(art,uv);
    if(!frame_blending) { return pixel; }
    vec2 local=fract(uv*atlas);
    pixel=premultiplied_mix(pixel,texture(art,frame_uv(local,next_frame,atlas)),frame_weight);
    if(action_weight<0.9999) {
        vec4 old=premultiplied_mix(
            texture(previous_art,frame_uv(local,previous_frame,previous_atlas)),
            texture(previous_art,frame_uv(local,previous_next,previous_atlas)),previous_weight);
        pixel=premultiplied_mix(old,pixel,action_weight);
    }
    return pixel;
}
float frame_alpha(vec2 uv,vec2 origin,vec2 cell) {
    vec2 edge = 0.5 / vec2(textureSize(art,0));
    vec2 safe = clamp(uv,origin+edge,origin+cell-edge);
    return animated_pixel(safe).a;
}
vec4 sticker_pixel(vec2 uv) {
    vec2 texel = 1.0 / vec2(textureSize(art,0));
    vec2 cell = 1.0/atlas;
    vec2 origin = floor(uv*atlas+vec2(0.00001))*cell;
    vec4 pixel = animated_pixel(uv);
    float outer = pixel.a;
    float inner = pixel.a;
    for (int i=0;i<12;i++) {
        vec2 direction=vec2(cos(float(i)*6.283185/12.0),sin(float(i)*6.283185/12.0));
        outer=max(outer,frame_alpha(uv+direction*texel*sticker_width,origin,cell));
        inner=max(inner,frame_alpha(uv+direction*texel*1.8,origin,cell));
    }
    float luma=dot(pixel.rgb,vec3(0.2126,0.7152,0.0722));
    vec3 hue=pixel.rgb/max(max(pixel.r,max(pixel.g,pixel.b)),0.001);
    hue=mix(vec3(dot(hue,vec3(0.333))),hue,1.16);
    vec3 poster=clamp(hue,0.0,1.0)*mix(0.60,1.0,step(0.47,luma));
    poster=mix(poster,ink_color.rgb,1.0-smoothstep(0.12,0.21,luma));
    vec3 result=mix(vec3(1.0),ink_color.rgb,step(0.28,inner));
    result=mix(result,poster,step(0.3,pixel.a));
    result=environment_colour(result,sticker_world_position);
    if(use_local_dye && !dye_protected) {
        vec4 paint=texture(local_dye,fract(uv*atlas));
        result=mix(result,mix(result*paint.rgb*1.4,paint.rgb,0.65),paint.a*step(0.3,pixel.a));
    }
    return vec4(result,outer);
}
