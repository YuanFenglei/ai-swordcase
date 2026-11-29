shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
#include "res://full_game/body.gdshaderinc"
uniform bool painted_body = false;
uniform bool original_art = false;
uniform float corpse_opacity = 1.0;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool occlusion_outline = true;
uniform vec4 occlusion_color : source_color = vec4(1.0,0.96,0.84,1.0);
uniform vec4 occlusion_ink : source_color = vec4(0.12,0.12,0.16,1.0);
uniform float occlusion_width_pixels = 2.0;
uniform float occlusion_rim_pixels = 1.0;
uniform float occlusion_depth_bias = 0.03;

float silhouette_alpha(vec2 uv, vec2 origin, vec2 cell) {
    // Zero outside this animation frame, including a half-texel safe border.
    vec2 edge = 0.5 / vec2(textureSize(art,0));
    if(any(lessThan(uv,origin+edge)) || any(greaterThan(uv,origin+cell-edge))) { return 0.0; }
    return animated_pixel(uv).a;
}

void fragment() {
    // Derivatives must be evaluated before divergent occlusion/discard branches.
    vec2 dx=dFdx(UV);
    vec2 dy=dFdy(UV);
    // Never show either artwork or an outline through the planet itself.
    vec3 ray=sticker_world_position-CAMERA_POSITION_WORLD;
    float ray_length=length(ray);
    vec3 direction=ray/max(ray_length,0.00001);
    float b=dot(CAMERA_POSITION_WORLD,direction);
    float discriminant=b*b-dot(CAMERA_POSITION_WORLD,CAMERA_POSITION_WORLD)+planet_radius*planet_radius;
    if(discriminant>=0.0) {
        float near_hit=-b-sqrt(discriminant);
        if(near_hit>0.0 && near_hit<ray_length-0.03) { discard; }
    }
    float depth=texture(scene_depth,SCREEN_UV).r;
    #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    vec3 ndc=vec3(SCREEN_UV,depth)*2.0-1.0;
    #else
    vec3 ndc=vec3(SCREEN_UV*2.0-1.0,depth);
    #endif
    vec4 scene_view=INV_PROJECTION_MATRIX*vec4(ndc,1.0);
    float scene_distance=-scene_view.z/scene_view.w;
    float actor_distance=-(VIEW_MATRIX*vec4(sticker_world_position,1.0)).z;
    vec4 pixel;
    float alpha_cutoff=0.28;
    if(scene_distance+occlusion_depth_bias<actor_distance) {
        if(!occlusion_outline || sprite_tint.a<0.01) { discard; }
        vec2 cell=1.0/atlas;
        vec2 origin=floor(UV*atlas+vec2(0.00001))*cell;
        float center=silhouette_alpha(UV,origin,cell);
        // Only the outside of the alpha silhouette; no body fill or cut edge.
        if(center>=0.28) { discard; }
        float inner=0.0;
        float outer=0.0;
        for(int i=0;i<16;i++) {
            float angle=float(i)*6.283185/16.0;
            vec2 step_uv=dx*cos(angle)+dy*sin(angle);
            inner=max(inner,silhouette_alpha(UV+step_uv*occlusion_width_pixels,origin,cell));
            outer=max(outer,silhouette_alpha(UV+step_uv*(occlusion_width_pixels+occlusion_rim_pixels),origin,cell));
        }
        pixel=mix(occlusion_ink,occlusion_color,smoothstep(0.20,0.45,inner));
        pixel.a*=smoothstep(0.20,0.45,max(inner,outer))*sprite_tint.a;
    } else if(original_art) {
        pixel=animated_pixel(UV)*sprite_tint;
        alpha_cutoff=0.0;
    } else if(painted_body) {
        pixel=painted_body_pixel(UV);
    } else {
        pixel=sticker_pixel(UV)*sprite_tint;
    }
    if(pixel.a<=0.0 || pixel.a<alpha_cutoff) { discard; }
    ALBEDO=pixel.rgb;
    // Scene depth is tested explicitly above; FX and other actors never write it.
    ALPHA=pixel.a*corpse_opacity;
}
