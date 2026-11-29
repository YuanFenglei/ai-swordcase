shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, cull_disabled, depth_draw_never;
#include "res://full_game/environment_state.gdshaderinc"
varying vec3 paint_world_position;
uniform sampler2D paint_map : source_color, filter_linear, repeat_disable;
uniform sampler2D identity_map : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(1.0);
uniform vec2 map_origin = vec2(0.0);
uniform sampler2D wet_map : filter_nearest, repeat_disable;
uniform float paint_clock = 0.0;
uniform bool color_assist = false;
uniform bool low_fx = false;
uniform bool reduce_flash = false;
void vertex() {
    paint_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
    float paint_visibility = environment_paint_visibility(paint_world_position);
    if (paint_visibility < 0.01) { discard; }
    vec2 p=map_origin+UV*map_size;
    vec2 wobble=vec2(sin(p.y*19.0)+sin(p.y*37.0)*0.35,sin(p.x*17.0)+sin(p.x*31.0)*0.35)*0.035;
    vec4 paint=texture(paint_map,UV+wobble/map_size);
    float wet_age=paint_clock-texture(wet_map,UV).r;
    // The wet front opens inside the existing footprint, then settles to its edge.
    // Simulation time keeps a paused or restored scene deterministic.
    float spread=1.0-pow(1.0-clamp(wet_age/0.18,0.0,1.0),3.0);
    float threshold=mix(0.62,0.43,spread);
    float aa=max(fwidth(paint.a),0.035);
    float mask=smoothstep(threshold-aa,threshold+aa,paint.a);
    mask*=smoothstep(0.0,0.045,wet_age);
    if(mask<0.01) { discard; }
    vec3 colour=paint.rgb/max(paint.a,0.02);
    float edge=1.0-smoothstep(threshold+0.04,0.82,paint.a);
    float layer=step(0.18,sin(p.x*1.8+p.y*0.7)+sin(p.y*2.1)*0.4);
    colour=mix(colour,colour*0.68,edge*0.60);
    if(!low_fx) {
        // Fixed world-space brush fibres stay on the painted surface as it dries.
        float fibres=pow(0.5+0.5*sin(p.x*41.0+sin(p.y*2.8)*1.7),9.0);
        float breaks=smoothstep(-0.35,0.55,sin(p.y*7.0+p.x*1.9));
        colour=mix(colour,colour*0.73,fibres*breaks*0.24);
        colour=mix(colour,mix(colour,vec3(1.0),0.15),layer*0.45);
    }
    if(color_assist) {
        float identity=round(texture(identity_map,UV).r*5.0);
        float angle=identity*0.523599;
        float coordinate=dot(p,vec2(cos(angle),sin(angle)));
        float pattern=step(0.88,fract(coordinate*(2.5+identity*0.3)));
        colour=mix(colour,vec3(1.0),pattern*0.14);
    }
    float wetness=1.0-smoothstep(0.16,0.80,wet_age);
    float wet_rim=smoothstep(threshold+0.05,threshold+0.14,paint.a)
        *(1.0-smoothstep(threshold+0.17,threshold+0.28,paint.a));
    float sheen=reduce_flash ? 0.0 : wetness*(0.035+wet_rim*0.22);
    ALBEDO=clamp(mix(colour,vec3(1.0),sheen),0.0,1.0);
    ALPHA=mask*mix(0.90,0.98,layer)*paint_visibility;
}
void light() {
    // Painted areas receive the same hard actor/prop shadows as bare ground.
    vec3 shade=mix(vec3(0.65,0.63,0.72),vec3(1.0),step(0.5,ATTENUATION));
    DIFFUSE_LIGHT+=shade*LIGHT_COLOR/PI;
}
