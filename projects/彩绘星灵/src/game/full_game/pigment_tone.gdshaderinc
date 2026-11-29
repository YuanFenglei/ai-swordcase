// Keep the pigment hue and a bounded share of the original material's light/dark detail.
vec3 surface_pigment(vec3 pigment, vec3 substrate) {
    float value = clamp(dot(substrate, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
    float shade = 0.52 + 0.46 * sqrt(value);
    return mix(pigment * shade, vec3(1.0), 0.07 * smoothstep(0.62, 1.0, value));
}
