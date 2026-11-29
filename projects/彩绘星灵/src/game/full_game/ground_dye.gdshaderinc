#include "res://full_game/pigment_tone.gdshaderinc"
#include "res://full_game/spray_mask.gdshaderinc"
uniform sampler2D spray_stamps : filter_linear, repeat_disable;

uniform sampler2DArray ground_pages : filter_nearest, repeat_disable;
uniform sampler2D stroke_records : filter_nearest, repeat_disable;
uniform sampler2D stroke_masks : filter_linear, repeat_disable;
uniform vec4 pigment_palette[6] : source_color;
uniform bool paint_fold = false;
uniform int paint_grid_half = 0;
uniform float paint_clock = 0.0;
uniform bool paint_assist = false;
uniform bool reduce_paint_flash = false;

float stored_spray(vec4 head, ivec2 addr, vec3 pos) {
    vec4 origin = texelFetch(stroke_records, addr + ivec2(1,0), 0);
    vec4 axis = texelFetch(stroke_records, addr + ivec2(2,0), 0);
    vec4 across = texelFetch(stroke_records, addr + ivec2(3,0), 0);
    vec4 clock = texelFetch(stroke_records, addr + ivec2(4,0), 0);
    vec3 delta = pos - origin.xyz;
    vec2 rect_uv = vec2(dot(delta, axis.xyz)/origin.w, across.w + dot(delta, across.xyz)/axis.w);
    if (any(lessThan(rect_uv,vec2(0.0))) || any(greaterThanEqual(rect_uv,vec2(1.0)))) { return 0.0; }
    if (head.z != 3.0 && rect_uv.x * clock.z > paint_clock - clock.y) { return 0.0; }
    if (head.w < 0.0) {
        vec2 size = texelFetch(stroke_records, addr + ivec2(5,0), 0).xy;
        return brush_coverage(rect_uv, vec4(clock.x,across.w,clock.w,0.0),size,int(head.z));
    }
    vec2 tile = vec2(mod(head.w,16.0),floor(head.w/16.0));
    return texture(spray_stamps, (tile + clamp(rect_uv,vec2(0.5/128.0),vec2(127.5/128.0))) / 16.0).r;
}

vec4 stroke_layer(int token, vec2 p, vec2 center, vec4 cell, vec3 pos) {
    if (token == 0) { return vec4(0.0); }
    int colour_id = token - 1;
    float alpha = 1.0;
    if (token >= 7) {
        ivec2 addr = ivec2((token % 32) * 16, token / 32);
        vec4 header = texelFetch(stroke_records, addr, 0);
        colour_id = int(header.y);
        alpha = header.x < 0.0 ? stored_spray(header, addr, pos) : 0.0;
        for (int part = 0; part < int(header.x); part++) {
            ivec2 part_addr = addr + ivec2(1 + 4 * part, 0);
            vec4 a = texelFetch(stroke_records, part_addr, 0);
            vec4 b = texelFetch(stroke_records, part_addr + ivec2(1,0), 0);
            vec2 uv = a.xy + a.zw * p.x + b.xy * p.y;
            if (paint_clock < b.z || any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) { continue; }
            if (header.x > 1.0) {
                vec3 clip = texelFetch(stroke_records, part_addr + ivec2(3,0), 0).xyz;
                if (distance(center, clip.xy) > clip.z) { continue; }
            }
            vec4 sheet = texelFetch(stroke_records, part_addr + ivec2(2,0), 0);
            float frame = min(sheet.w, floor((paint_clock - b.z) * b.w));
            vec2 size = vec2(256.0, sheet.z);
            vec2 pixel = sheet.xy + vec2(mod(frame,4.0),floor(frame/4.0)) * size;
            pixel += clamp(uv * size,vec2(0.5),size - 0.5);
            float mask = texture(stroke_masks, pixel / vec2(textureSize(stroke_masks,0))).r;
            alpha = mix(alpha,1.0,mask);
        }
    } else {
        alpha = smoothstep(0.0,0.045,paint_clock-cell.b);
    }
    vec3 pigment = pigment_palette[colour_id].rgb;
    if (token < 7 && cell.a > 0.0) {
        pigment = mix(pigment,vec3(0.44,0.49,0.49),0.7*(1.0-clamp(cell.a/3.0,0.0,1.0)));
    }
    if (paint_assist && token < 7) {
        float angle = float(colour_id) * 0.523599;
        float stripe = fract(dot(p, vec2(cos(angle),sin(angle))) * (2.5 + float(colour_id)*0.3));
        pigment = mix(pigment,vec3(1.0),step(0.88,stripe)*0.14);
    }
    if (!reduce_paint_flash) {
        pigment = mix(pigment,vec3(1.0),0.045*(1.0-smoothstep(0.16,0.80,paint_clock-cell.b)));
    }
    return vec4(pigment,alpha);
}

vec3 dyed_ground(vec3 original, vec3 displayed, vec2 p, vec3 pos, inout vec2 relief) {
    ivec2 cell = ivec2(floor(p*2.0));
    ivec2 block = ivec2(floor(vec2(cell)/64.0)) + ivec2(paint_grid_half);
    int side = 2 * paint_grid_half;
    if (any(lessThan(block,ivec2(0))) || any(greaterThanEqual(block,ivec2(side)))) { return displayed; }
    ivec2 local = ivec2(mod(vec2(cell),64.0));
    vec4 ids = texelFetch(ground_pages,ivec3(local,block.y*side+block.x),0);
    if (ids.r == 0.0) { return displayed; }
    vec2 center = (vec2(cell)+0.5)*0.5;
    vec4 lower = stroke_layer(int(ids.r),p,center,ids,pos);
    vec4 upper = stroke_layer(int(ids.g),p,center,ids,pos);
    float wet = reduce_paint_flash ? 0.0 : 1.0 - smoothstep(0.0,1.5,paint_clock-ids.b);
    float ink = mix(lower.a,1.0,upper.a);
    relief = max(relief, vec2(ink, wet*ink));
    vec3 base = mix(displayed, surface_pigment(lower.rgb, original), lower.a);
    vec3 tinted = mix(base, surface_pigment(upper.rgb, original), upper.a);
    return mix(tinted, displayed, ink * 0.14);
}
