#include "res://full_game/environment_state.gdshaderinc"
#ifdef STELE_VISIBILITY
#include "res://full_game/stele_visibility.gdshaderinc"
#endif
#ifdef SPRING_DECOR_PAINT
#include "res://full_game/ground_dye.gdshaderinc"
uniform float ground_dye_radius = 50.0;
#else
#include "res://full_game/pigment_tone.gdshaderinc"
#endif
uniform vec4 base_color : source_color = vec4(0.5,0.8,0.7,1.0);
uniform vec4 shadow_tint : source_color = vec4(0.46,0.44,0.56,1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform bool use_texture = false;
uniform bool use_vertex_color = false;
uniform float texture_strength : hint_range(0.0,0.4) = 0.16;
uniform bool use_surface_paint = false;
uniform sampler2D surface_paint : source_color, filter_nearest, repeat_disable;
uniform bool has_surface_wet = false;
uniform sampler2D surface_wet : filter_nearest, repeat_disable;
uniform float surface_clock;
varying float wet_gloss;
#ifdef STELE_STRATA
uniform float node_fill_progress = -1.0;
uniform vec2 node_fill_half_size = vec2(1.5, 3.1825);
#endif
// 风摆：只有 spring_decor 会把它设成非 0，其他材质保持 0 时整段跳过。
uniform float wind_strength = 0.0;
uniform float wind_radius = 1200.0;
varying vec3 local_position;
varying vec4 vertex_color;
varying vec3 world_position;
varying float recovered;
void vertex() {
    local_position = VERTEX;
    vertex_color=COLOR;
    #ifdef SPRING_DECOR_PAINT
    float greenery = smoothstep(0.02, 0.12, COLOR.g - max(COLOR.r, COLOR.b));
    vertex_color.rgb *= mix(vec3(1.0), meadow_tint, greenery);
    #endif
    world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    if (wind_strength > 0.0) {
        // 只有贴着球面 0.01~0.55m 的细长几何（草叶、花茎）摆动，
        // 树冠 / 风车 / 石头离球面更高，权重被压回 0，保持静止。
        vec3 up = normalize(VERTEX);
        float height = length(VERTEX) - wind_radius;
        #ifdef SPRING_DECOR_PAINT
        height -= UV.x;
        #endif
        float sway = smoothstep(0.01, 0.22, height) * (1.0 - smoothstep(0.30, 0.55, height));
        if (sway > 0.001) {
            vec3 tangent = normalize(cross(vec3(0.0, 1.0, 0.0), up) + vec3(1e-5));
            float phase = dot(VERTEX.xz, vec2(0.9, 0.55)) + TIME * 1.4;
            float gust = 0.55 + 0.45 * sin(TIME * 0.33 + VERTEX.x * 0.02);
            VERTEX += tangent * (sin(phase) * sway * gust * wind_strength);
        }
    }
}
#ifdef STELE_STRATA
vec3 stele_strata(vec3 stone, vec3 p) {
    // One continuous stack across the four mesh pieces, not four independent gradients.
    float drift = 0.020 * sin(p.x * 2.8 + p.z * 1.4) + 0.012 * sin(p.z * 5.6 - p.x * 3.0);
    float height = p.y / (2.0 * node_fill_half_size.y) + drift;
    float edge = max(0.018, fwidth(height));
    vec3 band = vec3(0.39, 0.35, 0.68);
    band = mix(band, vec3(0.34, 0.57, 0.79), smoothstep(0.20 - edge, 0.20 + edge, height));
    band = mix(band, vec3(0.34, 0.68, 0.52), smoothstep(0.38 - edge, 0.38 + edge, height));
    band = mix(band, vec3(0.86, 0.70, 0.36), smoothstep(0.56 - edge, 0.56 + edge, height));
    band = mix(band, vec3(0.80, 0.39, 0.32), smoothstep(0.75 - edge, 0.75 + edge, height));
    band = mix(band, vec3(0.75, 0.43, 0.63), smoothstep(0.91 - edge, 0.91 + edge, height));
    float grain = sin(height * 135.0 + 0.45 * sin(dot(p.xz, vec2(5.2, -3.6))));
    float grain_fade = 1.0 - smoothstep(0.18, 0.85, fwidth(height * 135.0));
    float seam = 1.0 - smoothstep(0.008, 0.045, abs(height - 0.46));
    return surface_pigment(band, stone) * (1.0 + grain * grain_fade * 0.052 - seam * 0.035);
}

float stele_chroma(vec3 p, float progress) {
    vec2 across = abs(p.xz);
    vec2 from_centre = vec2(min(across.x, across.y), p.y - node_fill_half_size.y);
    float distance_from_centre = length(from_centre / node_fill_half_size);
    float front = progress * 1.55;
    float wake = (1.0 - smoothstep(front - 0.075, front + 0.075, distance_from_centre))
        * smoothstep(0.0, 0.10, progress);
    return mix(0.25, 0.86, wake);
}
#endif

void fragment() {
    #ifdef STELE_VISIBILITY
    if (hides_stele_pixel(world_position, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) { discard; }
    #endif
    vec3 colour = base_color.rgb;
    if (use_texture) { colour *= texture(albedo_texture,UV).rgb; }
    if (use_vertex_color) { colour *= vertex_color.rgb; }
    recovered = environment_recovery(world_position);
    ALBEDO = environment_tone(colour, recovered);
    #ifdef STELE_STRATA
    if (node_fill_progress >= 0.0) {
        ALBEDO = mix(ALBEDO, stele_strata(colour, local_position),
            stele_chroma(local_position, node_fill_progress));
    }
    #endif
    // Splashes are composited over the stone; restoration only protects against new attack dye.
    wet_gloss = 0.0;
    float paint_visibility = environment_paint_visibility(world_position);
    if(use_surface_paint && paint_visibility>0.0) {
        vec4 paint=texture(surface_paint,UV2);
        ALBEDO=mix(ALBEDO,surface_pigment(paint.rgb,colour),paint.a*paint_visibility);
        if (has_surface_wet) {
            float wet = 1.0 - smoothstep(0.0,1.5,surface_clock-texture(surface_wet,UV2).r);
            wet_gloss = wet * paint.a * paint_visibility;
            NORMAL = normalize(NORMAL + vec3(-dFdx(paint.a),dFdy(paint.a),0.0)*wet_gloss*0.65);
        }
    }
    #ifdef SPRING_DECOR_PAINT
    if(paint_grid_half > 0 && paint_visibility>0.0) {
        vec3 unpainted = ALBEDO;
        vec3 up=normalize(world_position);
        vec2 tangent=up.xz;
        float span=length(tangent);
        float angle=atan(span,up.y);
        vec2 point=tangent/max(span,0.000001)*angle*ground_dye_radius;
        vec2 relief = vec2(0.0);
        if (paint_fold && angle > 0.00001) {
            ALBEDO=dyed_ground(colour,ALBEDO,point*(1.0-6.28318530718/angle),up*ground_dye_radius,relief);
        }
        ALBEDO=dyed_ground(colour,ALBEDO,point,up*ground_dye_radius,relief);
        ALBEDO=mix(unpainted,ALBEDO,paint_visibility);
        wet_gloss=relief.y*paint_visibility;
        NORMAL=normalize(NORMAL+vec3(-dFdx(relief.x),dFdy(relief.x),0.0)*wet_gloss*0.65);
    }
    #endif
    ROUGHNESS = mix(1.0,0.35,wet_gloss);
}
void light() {
    float lit = step(0.38,dot(NORMAL,LIGHT)) * step(0.5,ATTENUATION);
    vec2 p = local_position.xy + local_position.z * vec2(0.71,0.37);
    float spacing = 0.11;
    float aa = max(fwidth(p.x+p.y),0.002);
    float stripe = 1.0-smoothstep(0.018-aa,0.018+aa,abs(mod(p.x+p.y,spacing)-spacing*0.5));
    float fade = 1.0-smoothstep(0.025,0.09,aa);
    vec3 shade = mix(vec3(1.0),shadow_tint.rgb,0.48);
    shade=mix(vec3(dot(shade,vec3(0.333333))),shade,recovered);
    shade *= 1.0-stripe*texture_strength*fade;
    SPECULAR_LIGHT += LIGHT_COLOR*ATTENUATION*(wet_gloss*0.28*pow(max(dot(NORMAL,normalize(VIEW+LIGHT)),0.0),24.0));
    DIFFUSE_LIGHT += mix(shade,vec3(1.0),lit) * LIGHT_COLOR / PI;
}
