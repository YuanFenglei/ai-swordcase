shader_type spatial;
render_mode ambient_light_disabled;
#include "res://full_game/environment_state.gdshaderinc"
#include "res://full_game/ground_dye.gdshaderinc"
uniform vec4 paper : source_color = vec4(0.94,0.94,0.90,1.0);
uniform vec4 ground_color : source_color = vec4(0.74,0.85,0.80,1.0);
uniform vec4 pavement : source_color = vec4(0.92,0.85,0.75,1.0);
uniform vec4 shadow_tint : source_color = vec4(0.45,0.44,0.55,1.0);
uniform float radius = 1200.0;
uniform vec4 battle_rim = vec4(0.0);
uniform float texture_strength = 0.16;
uniform bool use_ground_texture = false;
uniform sampler2D ground_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Metre-scale detail retains paper tooth beneath the high-resolution illustrated map.
uniform float ground_paper_strength = 0.038;
uniform float ground_blade_strength = 0.16;
// Spring meadow tuning: patch contrast, blade grain and toon band softness.
uniform float meadow_patch = 0.07;
uniform float meadow_grain = 0.012;
uniform vec3 meadow_tint = vec3(1.0);
uniform float toon_softness = 0.055;
varying vec3 surface_position;
varying float terrain_elevation;
varying vec2 print_position;
varying float recovered;
varying float wet_gloss;
varying float meadow_tone;


// Cheap value noise so the meadow reads as soft rolling ground, not a flat fill.
float meadow_hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}


float meadow_noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(meadow_hash(i), meadow_hash(i + vec2(1.0, 0.0)), u.x),
        mix(meadow_hash(i + vec2(0.0, 1.0)), meadow_hash(i + vec2(1.0, 1.0)), u.x),
        u.y
    );
}


vec2 longitude_gradient(vec2 delta) {
    delta.x -= floor(delta.x + 0.5);
    return delta;
}


// One bent paint stroke per cell. Distances are softened by the pixel's projected width.
float blade_stroke(vec2 p, float footprint) {
    vec2 cell = floor(p);
    float seed = meadow_hash(cell + vec2(87.0, 31.0));
    vec2 f = fract(p) - vec2(0.28 + seed * 0.40, 0.5);
    float x = f.x + f.y * (seed - 0.5) * 0.80 + 0.64 * f.y * f.y;
    float taper = mix(0.045, 0.105, 1.0 - abs(f.y) * 2.0);
    float edge = 0.032 + footprint * 0.32;
    float stroke = 1.0 - smoothstep(taper, taper + edge, abs(x));
    float ends = 1.0 - smoothstep(0.18, 0.31 + edge, abs(f.y));
    return stroke * ends * (seed - 0.33);
}


float paper_grain(vec2 p, float footprint) {
    // Unequal horizontal/vertical frequency gives the close-up surface a paper tooth.
    return (meadow_noise(p * vec2(18.0, 25.0)) - 0.5)
        * (1.0 - smoothstep(0.020, 0.065, footprint));
}


float print_detail(vec3 position_m, vec3 normal, float footprint, float blades) {
    vec3 weights = abs(normal);
    // Three local metre planes keep the detail continuous and similarly sized at all latitudes.
    weights *= weights;
    weights *= weights;
    weights /= dot(weights, vec3(1.0));
    float blade_scale = 6.6;
    float blade_footprint = footprint * blade_scale;
    float blade_fade = 1.0 - smoothstep(0.15, 0.65, blade_footprint);
    vec3 tooth = vec3(0.0);
    if (footprint < 0.065) {
        tooth = vec3(paper_grain(position_m.yz, footprint), paper_grain(position_m.xz, footprint),
            paper_grain(position_m.xy, footprint));
    }
    vec3 stroke = vec3(0.0);
    if (blade_fade > 0.0 && blades > 0.0) {
        vec3 p = position_m * blade_scale;
        stroke = vec3(blade_stroke(p.yz, blade_footprint), blade_stroke(p.xz, blade_footprint),
            blade_stroke(p.xy, blade_footprint));
    }
    return dot(weights, tooth) * ground_paper_strength
        + dot(weights, stroke) * blade_fade * blades * ground_blade_strength;
}


void vertex() {
    // Paint descriptors use the base sphere's metre chart even on raised ground.
    surface_position = normalize(VERTEX) * radius;
    terrain_elevation = length(VERTEX) - radius;
}


void fragment() {
    vec3 n = normalize(surface_position);
    float angle = atan(length(n.xz), n.y);
    vec2 world_plane = n.xz / max(length(n.xz), 0.0000001) * angle * radius;
    vec2 p = mod(world_plane + vec2(10.0), vec2(20.0)) - vec2(10.0);
    print_position = p;
    // One quiet plaza, broad paving strips and tiny printed seams, all in metres.
    // Same 3.2 m great-circle road and ground colours as the accepted B preview.
    float road_distance = asin(clamp(abs(n.x), 0.0, 1.0)) * radius;
    float road = 1.0 - smoothstep(1.58, 1.62, road_distance);

    // Rolling spring meadow: two low-frequency layers give gentle slope shading,
    // one high-frequency layer gives the fine blade grain. Everything stays in
    // albedo so the toon light pass above can still band the result cleanly.
    // The polar mapping above is fine for the road band, but its angular
    // coordinate stretches ~1500x at the equator, so metre-scaled noise on it
    // reads as a flat wash. Sample the meadow in local XZ metres instead; over
    // a 16 m view the chord is indistinguishable from the arc.
    vec2 meadow_uv = surface_position.xz;
    float slope_a = meadow_noise(meadow_uv * 0.20);
    float slope_b = meadow_noise(meadow_uv * 0.38 + vec2(19.0, 7.0));
    // Blade grain used to be hash(floor(uv * 14.0)), which quantises the meadow
    // into 7 cm hard-edged cells: at the 16 m hero camera that is ~3 px per
    // cell and reads as mosaic noise. Sample the same noise smoothly instead so
    // the ground stays soft, then keep the amplitude low.
    float grain = meadow_noise(meadow_uv * 1.6 + vec2(41.0, 13.0));
    float meadow = (slope_a - 0.5) * 2.0 * meadow_patch + (slope_b - 0.5) * meadow_patch * 0.55;
    meadow += (grain - 0.5) * meadow_grain;

    vec3 grass = ground_color.rgb * meadow_tint * (1.0 + meadow);
    // Warmer, brighter crowns and slightly cooler troughs keep the meadow lively.
    grass = mix(grass, grass * vec3(1.05, 1.01, 0.94), clamp(slope_a * 0.5 - 0.1, 0.0, 1.0));
    meadow_tone = clamp(slope_a * 0.7 + slope_b * 0.3, 0.0, 1.0);

    vec3 base = mix(grass, pavement.rgb, road);
    // Optional hand-painted ground texture from the landing preview. It is
    // sampled at the equator so the poles do not smear, and it fully replaces
    // the meadow colour where it exists.
    if (use_ground_texture) {
        // Put the landing point at the texture equator, away from polar stretching.
        vec3 map_normal = vec3(n.x, n.z, -n.y);
        vec2 uv = vec2(
            atan(map_normal.z, map_normal.x) / 6.28318530718 + 0.5,
            acos(clamp(map_normal.y, -1.0, 1.0)) / 3.14159265359
        );
        // The longitude jumps at its wrap, but the footprint must stay local there.
        vec2 dx = longitude_gradient(dFdx(uv));
        vec2 dy = longitude_gradient(dFdy(uv));
        vec3 terrain = textureGrad(ground_texture, uv, dx, dy).rgb;
        // Preserve the illustrated edge blend, using the mirrored sample's own gradient.
        float seam = 1.0 - smoothstep(0.0, 0.008, min(uv.x, 1.0 - uv.x));
        if (seam > 0.0) {
            vec2 mirror = vec2(-1.0, 1.0);
            vec3 opposite = textureGrad(ground_texture, vec2(1.0 - uv.x, uv.y), dx * mirror, dy * mirror).rgb;
            terrain = mix(terrain, opposite, seam * 0.5);
        }
        // Longitude converges at each pole; fading tiny marks is better than a pinwheel.
        vec3 polar_grass = textureLod(ground_texture, vec2(0.5, 0.01), 0.0).rgb;
        base = mix(terrain, polar_grass, smoothstep(0.96, 0.999, abs(map_normal.y)));
        // Only yellow-green paint gets the blade marks, not the roads or blue/green water.
        float blades = smoothstep(-0.03, 0.075, base.g - base.r)
            * smoothstep(0.035, 0.16, base.r - base.b);
        base *= mix(vec3(1.0), meadow_tint, blades);
        float footprint = max(length(dFdx(surface_position)), length(dFdy(surface_position)));
        base *= 1.0 + print_detail(surface_position, n, footprint, blades);
    }

    base *= mix(vec3(1.0), vec3(1.08, 1.045, 0.96), smoothstep(0.15, 1.5, terrain_elevation));
    recovered = environment_recovery(surface_position);
    vec3 displayed = environment_tone(base, recovered);
    ALBEDO = displayed;
    float paint_visibility = environment_paint_visibility(surface_position);
    vec2 relief = vec2(0.0);
    if (paint_grid_half > 0 && paint_visibility > 0.0) {
        if (paint_fold && angle > 0.00001) {
            vec2 across_pole = world_plane * (1.0 - 6.28318530718 / angle);
            ALBEDO = dyed_ground(base, ALBEDO, across_pole,surface_position,relief);
        }
        ALBEDO = dyed_ground(base, ALBEDO, world_plane,surface_position,relief);
        ALBEDO = mix(displayed, ALBEDO, paint_visibility);
        relief *= paint_visibility;
    }
    if (battle_rim.w > 0.0) {
        float edge = abs(distance(n * planet_radius, battle_rim.xyz) - battle_rim.w);
        ALBEDO = mix(ALBEDO, vec3(0.92, 0.70, 0.36), 0.8 * (1.0 - smoothstep(0.07, 0.17, edge)));
    }
    NORMAL = normalize(NORMAL + vec3(-dFdx(relief.x), dFdy(relief.x), 0.0) * relief.y * 0.65);
    wet_gloss = relief.y;
    ROUGHNESS = mix(1.0,0.35,relief.y);
}


void light() {
    float ndl = dot(NORMAL, LIGHT);
    // Three-step toon ramp: shadow, mid tone, lit crown. Soft bands keep the
    // Japanese anime cel look without the hard staircase of a bare step().
    float band_shadow = smoothstep(-0.34, -0.34 + toon_softness * 8.0, ndl);
    float band_mid = smoothstep(0.16, 0.16 + toon_softness * 8.0, ndl);
    float band_lit = smoothstep(0.58, 0.58 + toon_softness * 8.0, ndl);
    // Ladder upward from the shadow floor so the lit crown reaches full brightness;
    // summing the three weights would dim every pixel by ~half.
    float toon = 0.62;
    toon = mix(toon, 0.82, band_mid);
    toon = mix(toon, 1.0, band_lit);
    float lit = smoothstep(0.26, 0.50, ndl) * step(0.5, ATTENUATION);
    float footprint = max(fwidth(print_position.x), fwidth(print_position.y));
    float hatch = step(0.73, fract((print_position.x + print_position.y) * 7.0));
    vec2 dots = fract(print_position * 5.0) - 0.5;
    float dot_pattern = 1.0 - smoothstep(0.10, 0.16, length(dots));
    float fade = 1.0 - smoothstep(0.045, 0.15, footprint);
    vec3 shade = mix(vec3(1.0), shadow_tint.rgb, 0.32);
    shade = mix(vec3(dot(shade, vec3(0.333333))), shade, recovered);
    // Paper hatching is a print texture, not ground detail: keep it very faint so
    // the meadow reads as smooth paint instead of a dirty hatch field.
    shade *= 1.0 - max(hatch, dot_pattern) * texture_strength * 0.08 * fade;
    // Paper hatching only survives where the meadow is already in shadow.
    toon *= mix(1.0, 0.94 + meadow_tone * 0.10, recovered);
    SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (wet_gloss * 0.28 * pow(max(dot(NORMAL,normalize(LIGHT+VIEW)),0.0),24.0));
    DIFFUSE_LIGHT += mix(shade * toon, vec3(toon), lit) * LIGHT_COLOR / PI;
}
